# Auto Complete step 1 (map of floors, route search, target, blue route) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** dzr clicks a spot, presses Start, and TASpectrum plans a route of walks, jumps and falls from the character
to that spot and draws it in the TAS path's blue, without moving the character yet.

**Architecture:** Three pure-ish modules under `src2/world/auto/` (floors = the map, moves = which jumps / falls
reach, checked with the trajectory sim, route = an A*-style search run in time slices) and one engine module
`world/autocomplete` (target picking, planning each frame within a budget, drawing, status). A new **Auto** tab in
both interfaces holds Pick target, Start, Clear and the status line. Step 2 (following the route) will extend Start.

**Tech Stack:** Luau (conservative syntax), TASpectrum 3 (src2/, bundled by tools/build3.sh from src2/modules.txt),
headless mock tests (tests3/, `bash tools/build_test3.sh NAME` + `luau run_NAME.lua`).

**Spec:** `docs/superpowers/specs/2026-12-14-auto-complete-design.md` (approved by dzr 2026-12-14). This plan is the
spec's build step 1 only: "Floors + route search + target picking + the blue route drawn (no moving yet)".

## Global Constraints

- Conservative Luau: no `+=`, `//`, backtick strings, `continue`, if-expressions; at most 200 locals per function.
- No network code. No mention of any outside script (code, comments, help, README, update log, commits, PRs).
- Settings / controls: Auto Complete has no key binds by default; this step adds no settings.
- Auto Complete off (never started) = TASpectrum behaves exactly as now: nothing scanned, nothing drawn, no frame cost
  beyond one boolean check.
- Planning never takes more than **3 ms of a frame** (the budget dzr accepted for the trajectory); it continues next
  frame.
- The route is drawn with the TAS path's colours: walks / falls in `tasPathColor` (default #00AAFF, the blue), jumps in
  `tasPathJumpColor`, thickness `trajectoryThickness`, using `world/trajectory/draw` (`Draw:line(id, points, color,
  thickness, false)`).
- Every jump / fall in a route is checked with the trajectory sim (`Sim.run`) before it is accepted.
- Tests headless only until dzr says the Real MCP is connected; say so in every report.
- Version 3.22, update log entry "Auto Complete: route preview".

## Review Focus

1. A clicked spot in empty air or on the sky (the ray hits nothing) -> no target is set, status "No part there", the
   old target (if any) is kept. Test in Task 4.
2. The character standing on no floor (falling, or on terrain / a mesh the map didn't read) -> Start says "Not standing
   on a part" and plans nothing. Test in Task 4.
3. Target on the same floor the character stands on -> a one-step walk route, drawn. Test in Task 3.
4. A huge map (thousands of parts) -> scanning and searching spread over frames, never more than the budget in one
   frame; Clear / Unload during planning stops it cleanly. Test in Task 4 (budget + Clear mid-plan).
5. A click to pick the target while in Create mode must not also pause / unpause. Test in Task 4.

---

### Task 1: The map of floors

**Files:**
- Create: `src2/world/auto/floors.lua`
- Modify: `src2/modules.txt` (add `world/auto/floors` after `world/trajectory`)
- Test: `tests3/test_autofloors.lua`

**Interfaces:**
- Produces:
  - `Floors.of(part: BasePart, maxSlope: number) -> floor?` where `floor = { part, c: Vector3 (top centre), u: Vector3,
    v: Vector3 (unit horizontal axes of the top), hu: number, hv: number (half extents along u / v), y: number (top
    height at c), normal: Vector3 (the top's up normal), truss: boolean }`. nil when the part has no walkable top
    (its most vertical axis is steeper than `maxSlope` degrees and it isn't a wedge), is not CanCollide, or is a
    Ball. Block parts, SpawnLocation, TrussPart (truss = true) and MeshPart / UnionOperation (their bounding box's top,
    an approximation: a script can't read their collision shape) give their top face; a WedgePart gives its slope.
  - `Floors.heightAt(floor, x: number, z: number) -> number` (the top's height there; flat floors = `floor.y`).
  - `Floors.inside(floor, pos: Vector3, margin: number) -> boolean` (pos's X / Z within the outline shrunk by margin).
  - `Floors.nearest(floor, pos: Vector3, margin: number) -> Vector3` (the point of the outline shrunk by margin closest
    to pos, at the top's height).
  - `Floors.gap(a, b) -> number` (horizontal distance between the two outlines; 0 when they overlap).
  - `Floors.Map.new(exclude: {Instance}) -> map` with `map:scan(lo: Vector3, hi: Vector3, slice?)` (reads parts in the
    box through `workspace:GetPartBoundsInBox`, skipping descendants of `exclude`, CanCollide false parts and parts
    named `HappaTASIgnore` / under the camera; yields through `slice` like `Sim.run`'s `opts.slice`),
    `map.floors: {floor}`, `map:floorUnder(pos: Vector3, below: number) -> floor?` (a ray down from pos, at most
    `below` studs, the floor of the part it hits).

- [ ] **Step 1: Write the failing test** `tests3/test_autofloors.lua` (`check(boot(30), "boots")`, then
  `local Floors = __T3("world/auto/floors")`), parts built like `tests3/test_trajectory.lua`'s `part(name, size, pos)`:
  - `section("a block")`: a 10 x 2 x 6 part at (0, 1, 0): `f.y == 2`, `f.hu, f.hv == 5, 3` (in either order with u / v),
    `f.normal == Vector3.yAxis`, `Floors.inside(f, Vector3.new(4, 2, 2), 0) == true`, `inside(..., 4.9, 2, 0, margin 1)
    == false`.
  - `section("tilted")`: the same block rotated 30 degrees about X: `heightAt(f, 0, 1)` is within 1e-6 of
    `2/cos(30°)`-style height from the rotated top plane (compute the expected value in the test from the part's
    CFrame); rotated 60 degrees with maxSlope 89: still a floor (its nearest-to-vertical axis is 30 degrees off);
    a part rotated 90 degrees about X (a wall, 10 x 2 x 6 standing up): its top (the 2 x 10 face) is a floor of hv 1.
  - `section("not floors")`: CanCollide false -> nil; Ball shape -> nil.
  - `section("a wedge")`: WedgePart 4 x 4 x 8 at (0, 2, 0): `f.normal.Y` within 1e-6 of `cos(atan(4/8))`;
    `heightAt` at the low end lower than at the high end.
  - `section("nearest and gap")`: two blocks 4 studs apart along X: `gap == 4`; overlapping blocks: `gap == 0`;
    `nearest(a, far point, 0.5)` lies on a's outline 0.5 inside.
  - `section("the map")`: 3 parts + the character: `map:scan(lo, hi)` gives exactly the 3 parts' floors (not the
    character's); `map:floorUnder(rootPos, 10)` returns the floor of the part under the character; a part outside
    the box is not in `map.floors`.

- [ ] **Step 2: Run it to make sure it fails**
  Run: `bash tools/build_test3.sh autofloors >/dev/null 2>&1; cd tests3; timeout 600 luau run_autofloors.lua | grep -a 'FAIL\|RESULT'`
  Expected: an error / FAIL that `world/auto/floors` is missing.

- [ ] **Step 3: Implement `src2/world/auto/floors.lua`** per the Interfaces block. The walkable top: of the part's
  three axes the one with the largest |Y| is "up" (flip it to point up); `maxSlope` compares its angle to vertical.
  A wedge's slope normal is `(cf.UpVector * size.Z - cf.LookVector * size.Y).Unit` (Roblox's WedgePart rises towards
  -Z); its outline is the wedge's X x Z footprint.

- [ ] **Step 4: Run it to make sure it passes** (same command). Expected: `RESULT N passed, 0 failed`.

- [ ] **Step 5: Commit** `git add src2/world/auto/floors.lua src2/modules.txt tests3/test_autofloors.lua` with message
  "Auto Complete: the map of floors".

### Task 2: Moves between floors, checked with the trajectory sim

**Files:**
- Create: `src2/world/auto/moves.lua`
- Modify: `src2/modules.txt` (add `world/auto/moves` after `world/auto/floors`)
- Test: `tests3/test_automoves.lua`

**Interfaces:**
- Consumes: Task 1's `floor`, `Floors.nearest`, `Floors.gap`, `Floors.inside`, `Floors.heightAt`; `Sim.run(start,
  input, world, opts)` (src2/world/trajectory/sim.lua header); a `body` template = the table
  `E.trajectory:start(false)` returns (box, ground, walkSpeed, jumpSpeed, maxSlope, gravity, ...); a sim `world` =
  `E.trajectory:world()`.
- Produces:
  - `Moves.reach(body, rise: number) -> number` horizontal studs a running jump covers landing `rise` studs higher
    (negative = lower); 0 when `rise` is above the jump's top. Formula: v = `body.jumpSpeed * Sim.JUMP_SCALE`,
    g = `body.gravity`, t = (v + sqrt(v^2 - 2 g rise)) / g, reach = `body.walkSpeed * t`.
  - `Moves.STEP_UP = 2` (studs a walk may step up), `Moves.EDGE = 1` (studs takeoff / landing stay inside an outline).
  - `Moves.link(a: floor, b: floor, from: Vector3, body) -> step?` where `step = { kind = "walk" | "jump" | "fall",
    from = a, to = b, p: Vector3 (takeoff on a, at a's top), q: Vector3 (landing on b, at b's top), time: number }`:
    walk when `Floors.gap(a, b) <= 0.5` and b's top is at most `STEP_UP` above and at most `STEP_UP` below a's at the
    crossing; fall when b is lower by more than `STEP_UP` and `gap <= Moves.reach(body, rise)`; jump when b is higher
    or the gap is wider than a walk, `gap <= Moves.reach(body, rise)`; nil otherwise. p = `Floors.nearest(a, centre of
    b, EDGE)`, q = `Floors.nearest(b, p, EDGE)`. `time` = walk distance / walkSpeed for walks (filled by `check` for
    jumps / falls).
  - `Moves.check(step, body, world) -> points?` runs `Sim.run` from standing at `step.p` (pos = p + (0, body.ground, 0),
    vel = the direction p -> q flattened x walkSpeed, onFloor = true, state "Running"), input `{ move = that direction,
    tap = (step.kind == "jump") }`, opts `{ time = 3, every = 1 / 60 }`; returns the points up to the first one that is
    falling (or level, for a walk off) and within 0.5 studs of `heightAt(b) + body.ground` with `Floors.inside(b, point,
    0)`; sets `step.time` to that point's `points.t`. nil when no such point (the move doesn't land on b).

- [ ] **Step 1: Write the failing test** `tests3/test_automoves.lua` (boot, `E.trajectory:start(false)` as the body
  after the character has loaded on the mock floor, `E.trajectory:world()` as the world, parts built in the test):
  - `section("reach")`: at walkSpeed 16, jumpSpeed 50, gravity 196.2: `reach(body, 0)` within 0.05 of
    `16 * 2 * 53 / 196.2` (≈ 8.64); `reach(body, 7.5) == 0` (above the 7.27 top); `reach(body, -10) > reach(body, 0)`.
  - `section("walk")`: two touching blocks, the second 1 stud higher -> `link(...).kind == "walk"`; 3 studs higher ->
    `"jump"`.
  - `section("jump")`: a 4-stud gap at the same height -> `"jump"`, `check` returns points whose last point is inside
    b and `step.time` between 0.3 and 0.8; a 12-stud gap -> `link == nil`.
  - `section("fall")`: b 10 lower and 3 away -> `"fall"`, `check` lands (points' last Y within 0.5 of b's top +
    ground).
  - `section("a wall in the way")`: a 4-stud gap with a tall wall part between them -> `link` gives a jump but `check`
    returns nil (the sim hits the wall).

- [ ] **Step 2: Run it to make sure it fails.** Run: `bash tools/build_test3.sh automoves >/dev/null 2>&1; cd tests3;
  timeout 600 luau run_automoves.lua | grep -a 'FAIL\|RESULT'`. Expected: FAIL / error, `world/auto/moves` missing.

- [ ] **Step 3: Implement `src2/world/auto/moves.lua`** per the Interfaces block.

- [ ] **Step 4: Run it to make sure it passes.** Expected: `RESULT N passed, 0 failed`.

- [ ] **Step 5: Commit** `src2/world/auto/moves.lua src2/modules.txt tests3/test_automoves.lua`, message "Auto
  Complete: walks, jumps and falls between floors, checked with the sim".

### Task 3: The route search

**Files:**
- Create: `src2/world/auto/route.lua`
- Modify: `src2/modules.txt` (add `world/auto/route` after `world/auto/moves`)
- Test: `tests3/test_autoroute.lua`

**Interfaces:**
- Consumes: Task 1 (`map`, `floor`, `Floors.*`), Task 2 (`Moves.link`, `Moves.check`, `step`).
- Produces:
  - `Route.new(map, startFloor: floor, startPos: Vector3, goalFloor: floor, goalPos: Vector3, body, world) -> search`
  - `search:run(slice?) -> boolean` (true when finished; yields through `slice` like `Sim.run`, so the caller can run it
    inside a coroutine with a deadline).
  - after it finishes: `search.result = { reached: boolean, steps: {step}, closest: number }` — `steps` from the start
    to the goal floor (the last step a walk to `goalPos`), or, when unreachable, to the explored floor whose arrival
    point is nearest the goal; `closest` = that arrival point's distance to `goalPos` (0 when reached).
  - `Route.points(steps, body) -> walks: {Vector3|false}, jumps: {Vector3|false}` the line to draw: walk legs as straight
    segments at root height (`+ body.ground`), jump / fall legs as their sim points; `false` between legs of the other
    kind (Draw's break marker).
- Search rules (the algorithm the signature leaves open):
  - Nodes are floors; each reached floor keeps its arrival point (`at`), cost so far (seconds) and the step that
    reached it. Neighbours: every floor of the map with `Floors.gap <= Moves.reach(body, -50) + 1`; the edge is
    `Moves.link(a, b, at[a], body)`; jumps / falls must pass `Moves.check` (cached per (a, b) pair).
  - Cost of an edge = walk time from `at[a]` to `step.p` (distance / walkSpeed) + `step.time` + a penalty: jump 0.25 s,
    fall 0.1 s (prefer walking, the spec's "easiest route").
  - Heuristic = horizontal distance from `at` to `goalPos` / walkSpeed. Pop the lowest cost + heuristic first.
  - Done when the goal floor is popped (then append the final walk to goalPos), or when nothing is left.

- [ ] **Step 1: Write the failing test** `tests3/test_autoroute.lua` (boot; parts built in a folder; body / world from
  `E.trajectory`; run `search:run()` with no slice):
  - `section("same floor")`: start and goal on one block -> `reached`, one walk step, `closest == 0`.
  - `section("stairs")`: 4 blocks each 1.5 higher and touching -> reached with 3 walk steps (no jumps).
  - `section("a gap")`: start block, 4-stud gap, goal block -> reached, steps = { jump, walk }.
  - `section("walk around rather than jump")`: a gap that can be jumped and a bridge around it that costs less than 1 s
    more -> the route has no jump... and when the bridge costs 5 s more, the route jumps (checks the 0.25 s penalty is
    a preference, not a ban).
  - `section("unreachable")`: goal block 30 studs away over a gap -> `reached == false`, steps end on the start block's
    edge nearest the goal, `closest` within 1 of the expected distance.
  - `section("the line")`: `Route.points` of the gap route: walks start at the start pos + ground and contain `false`
    where the jump leg is; jumps = the jump's sim points.
  - `section("slices")`: with a `slice` whose `sliceEnd` is already past, `run` yields at least once and still gives
    the same result when resumed to the end.

- [ ] **Step 2: Run it to make sure it fails.** Run: `bash tools/build_test3.sh autoroute >/dev/null 2>&1; cd tests3;
  timeout 600 luau run_autoroute.lua | grep -a 'FAIL\|RESULT'`. Expected: FAIL / error, `world/auto/route` missing.

- [ ] **Step 3: Implement `src2/world/auto/route.lua`** per the Interfaces block and the search rules (a binary heap
  keyed on cost + heuristic).

- [ ] **Step 4: Run it to make sure it passes.** Expected: `RESULT N passed, 0 failed`.

- [ ] **Step 5: Commit** `src2/world/auto/route.lua src2/modules.txt tests3/test_autoroute.lua`, message "Auto
  Complete: the route search".

### Task 4: The Auto Complete module (target, planning in slices, drawing, status)

**Files:**
- Create: `src2/world/autocomplete.lua`
- Modify: `src2/modules.txt` (add `world/autocomplete` after `world/auto/route`), `src2/main.lua` (create it after the
  trajectory: `E.auto = guard(E.plugins:add(AutoComplete.new(E)), "autocomplete")`), `src2/engine/frame.lua` (in the
  InputBegan handler, right after the `isOverOwnUI` line: `if E.auto and E.auto:takesClick(inp) then return end`)
- Test: `tests3/test_autocomplete.lua`

**Interfaces:**
- Consumes: Tasks 1-3; `E.trajectory:start(false)`, `E.trajectory:world()`; `Draw.new(parent, opts)`,
  `Draw:line`, `Draw:hide`, `Draw:destroy`; `E.pipe:add(stage, order, name, fn)` (returns a remover);
  `E.inputs:isOverOwnUI(inp)`; `E.bus:emit(event, ...)`.
- Produces (step 2 and the UI rely on these):
  - `AutoComplete.new(E)` (`name = "autocomplete"`), fields `E.auto.target: Vector3?`, `E.auto.status: string`,
    `E.auto.route: result?` (the last finished search's result), `E.auto.picking: boolean`, `E.auto.planning: boolean`.
  - `E.auto:pick()` -> picking on; the next left click in the world (not over a TASpectrum window) sets `target` to the
    hit point of `workspace.CurrentCamera:ViewportPointToRay(mouse.X, mouse.Y)` (mouse = `UIS:GetMouseLocation()`)
    raycast 1000 studs excluding the character; a miss keeps the old target, status "No part there"; Escape cancels
    (status "Picking cancelled"). While picking, status "Click where to go (Esc cancels)".
  - `E.auto:takesClick(inp) -> boolean` true for the left click that picking consumes (so it never pauses / unpauses).
  - `E.auto:start()` -> plans from the floor under the character to the target's floor: no target -> status "Pick a
    target first"; no floor under the character (`map:floorUnder(root, body.ground + 4)`) -> "Not standing on a part";
    otherwise scans the box around start and target grown by 60 studs, then searches, both in a coroutine resumed by a
    PreRender pipe handler (order 239, name "auto.plan") with a 3 ms deadline per frame; status "Planning..." then
    "Route found: N moves" or "No way found (closest N studs)"; draws the route.
  - `E.auto:clear()` -> stops planning, hides the line and the target marker, target nil, status "".
  - Every status change emits `E.bus:emit("autoStatus", status)`.
  - Drawing: its own `ScreenGui` "TASpectrumAuto" next to the trajectory's (the same parent rule as
    `Trajectory`'s draw code), `Draw` line ids "autoWalk" (tasPathColor) and "autoJump" (tasPathJumpColor), and the
    target marker "autoTarget" (a small 3-line cross, 1 stud each way, in tasPathJumpColor).
  - Unload (`life` cleanup): stops planning, destroys the draw and the ScreenGui.

- [ ] **Step 1: Write the failing test** `tests3/test_autocomplete.lua` (`-- needs: ui`; boot; character loaded; parts
  in a folder: the floor under the character plus a block 4 studs past a gap):
  - `section("nothing until used")`: after boot, `E.auto.status == ""`, no "TASpectrumAuto" gui, no "auto.plan" pipe
    entry.
  - `section("pick a target")`: `E.auto:pick()`; status says "Click where"; move `M.mouse` over the far block and
    `M.click(Enum.UserInputType.MouseButton1)`; `E.auto.target` within 0.01 of the expected hit point; `picking ==
    false`.
  - `section("a click in Create mode doesn't pause")`: `E.modes:create()`, steps until recording, `pick()`, click ->
    `E.paused` unchanged.
  - `section("a miss")`: pick, mouse on the sky, click -> target unchanged, status "No part there".
  - `section("Esc")`: pick, `M.pressKey(Enum.KeyCode.Escape)` -> picking false, status "Picking cancelled".
  - `section("start")`: `start()`; step frames until `planning == false` (at most 600); status starts with "Route
    found"; `route.reached == true`; the "autoWalk" and "autoJump" lines have visible segments.
  - `section("budget")`: with `M.clockStep` making each `os.clock()` read advance, count how many times the plan
    coroutine runs per frame stays within the 3 ms deadline (check the handler returns once `os.clock() > start +
    0.003`, i.e. planning a 400-block grid takes more than one frame).
  - `section("clear mid-plan")`: start on the 400-block grid, one frame, `clear()` -> `planning == false`, lines hidden,
    pipe entry gone.
  - `section("no target / no floor")`: `clear()` then `start()` -> "Pick a target first"; teleport the root 50 studs up
    with a target set -> "Not standing on a part".
  - `section("unload")`: unload TASpectrum -> no "TASpectrumAuto" gui left.

- [ ] **Step 2: Run it to make sure it fails.** Run: `bash tools/build_test3.sh autocomplete >/dev/null 2>&1; cd
  tests3; timeout 600 luau run_autocomplete.lua | grep -a 'FAIL\|RESULT'`. Expected: FAIL / error (no `E.auto`).

- [ ] **Step 3: Implement `src2/world/autocomplete.lua`** and the `main.lua` / `frame.lua` lines per the Interfaces
  block. The pipe handler is added by `start()` and removed when planning ends, `clear()` or Unload (Auto Complete off
  costs nothing per frame).

- [ ] **Step 4: Run it to make sure it passes.** Expected: `RESULT N passed, 0 failed`.

- [ ] **Step 5: Commit** the four files and the test, message "Auto Complete: target, planning in slices, the blue
  route".

### Task 5: The Auto tab in both interfaces

**Files:**
- Create: `src2/ui/compact/auto.lua`
- Modify: `src2/ui/compact/compact.lua` (`Compact.TABS = { "controls", "settings", "physics", "auto", "help", "more" }`,
  build the page after the Physics page: `self.autoPage = TAuto.build(self)`), `src2/ui/classic/tree.lua` (seven tabs:
  each tab button 1/7 wide in the order Controls, Settings, Physics, Auto, Saves, Help, More; a `TextButton
  "AutoToggle"` Text "Auto"; a `ScrollingFrame "AutoFrame"` like `PhysicsFrame` holding TextButtons `PickTarget`
  ("Pick target"), `Start` ("Start"), `Clear` ("Clear") at y 12 / 52 / 92 (360 x 30) and a TextLabel `Status` at y 132),
  `src2/ui/classic/classic.lua` (`TABS` gets "Auto" after "Physics"; the touch layout's tab positions become sixths:
  Settings 0, Physics 1/6, Auto 2/6, Saves 3/6, Help 4/6, More 5/6; the three buttons call `E.auto:pick()`,
  `E.auto:start()`, `E.auto:clear()`), `src2/modules.txt` (add `ui/compact/auto` before `ui/compact/compact`),
  and the tests that pin the tab lists / widths (`tests3/test_classictree.lua`, `tests3/test_physicstab.lua`, others
  found by `grep -ln "PhysicsToggle\|Compact.TABS\|1/6" tests3/test_*.lua`).
- Test: `tests3/test_autotab.lua`

**Interfaces:**
- Consumes: Task 4's `E.auto:pick() / start() / clear()`, `E.auto.status`, the bus event "autoStatus"; Tasability
  parts `P.button(ctx, parent, label, { onClick })` (src2/ui/compact/parts.lua).
- Produces: `TAuto.build(cp) -> page` with `page.pick`, `page.start`, `page.clear` (P.button objects) and
  `page.status` (TextLabel); the classic frame's `Status` label. Both labels follow "autoStatus".

- [ ] **Step 1: Write the failing test** `tests3/test_autotab.lua` (`-- needs: ui`):
  - Tasability: `ui.compact.tab` can be set to "auto" (`cp:showTab("auto")`); its page has three buttons labelled
    "Pick target", "Start", "Clear" and a status label; clicking "Pick target" (the button's onClick) sets
    `E.auto.picking == true` and the label shows "Click where to go (Esc cancels)".
  - HappaTAS (classic): `MainMenu.AutoToggle` exists with Text "Auto"; the 7 toggles are each 1/7 of the menu wide, in
    the order above; clicking `AutoFrame.PickTarget` sets picking; the `Status` label follows a status change
    (`E.auto:clear()` -> "").
  - Touch layout (mock touch device, as `tests3/test_touch.lua` sets it up): six tabs at sixths, Auto at 2/6.

- [ ] **Step 2: Run it to make sure it fails.** Run: `bash tools/build_test3.sh autotab >/dev/null 2>&1; cd tests3;
  timeout 600 luau run_autotab.lua | grep -a 'FAIL\|RESULT'`. Expected: FAIL (no Auto tab).

- [ ] **Step 3: Implement** the tab in both interfaces per the Files block, then update the pinned tab tests.

- [ ] **Step 4: Run `autotab`, `classictree`, `physicstab`, `touch` and every pinned test found.** Expected: all
  `0 failed`.

- [ ] **Step 5: Commit** message "Auto Complete: the Auto tab in both interfaces".

### Task 6: Version 3.22, help, README, release

**Files:**
- Modify: `src2/config.lua` (VERSION "3.22", LABEL "V3.22"), `src2/ui/updatelog.lua` (`{ heading = "V3.22", bullets
  = { "Auto Complete: route preview" } }` first), the help text (`src2/ui/win/helptext.lua`: a topic "Auto Complete":
  pick a spot, Start plans and draws the route in blue, it doesn't move yet, walks / jumps / falls only, no danger
  checks yet), `README.md` (Latest version, an Auto tab paragraph, a history bullet), the version pins
  (`tests3/test_bundle.lua`, `test_help.lua`, `test_main.lua`, `test_updatelog.lua`: same pattern as 3.21), `wow`,
  `wow1`.

- [ ] **Step 1: Update the version pins in the tests first; run `updatelog`, `help`, `main`, `bundle`.** Expected: FAIL
  on 3.21 vs 3.22.
- [ ] **Step 2: Make the version / help / README / update log changes; rerun those four.** Expected: `0 failed`.
- [ ] **Step 3: Full gate in the background:** `timeout 3600 bash tools/test_all3.sh > ../gate322.log 2>&1`. Expected:
  every suite passes except the bench's "idle" / "idle moving" SLOWER lines (they fail on main too); the bench shows no
  new SLOWER line (Auto Complete off costs nothing).
- [ ] **Step 4: Release:** `bash tools/release3.sh`, `bash tools/check_release3.sh`, `python3 tools/check_readme3.py`.
  Expected: `check_release3: OK (wow = wow1 = TASpectrum 3.22)`, `check_readme3: OK`.
- [ ] **Step 5: Commit** "TASpectrum 3.22: version, update log, help, README, release build".
