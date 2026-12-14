# Auto Complete Step 2: A Smarter Planner Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The route preview finds wraps (simple, stickout, around cylinders), headhitters and truss climbs, never walks through a wall, treats upright cylinders as round floors, marks which moves are tight, and shows a looping "Pathfinding" text with a cancel hint while it plans.

**Architecture:** The trajectory sim learns to run a timed script (input that changes over time) instead of one constant input; the current trajectory line passes no script and stays exactly as it is. A new `world/auto/recipes` module builds the variations of a move (takeoff spot, running / standing, W held or let go, turning in mid-air, shift lock) as scripts and keeps the first that lands in the sim; the route search uses it for every jump, fall and climb, with techniques priced high so they are only taken when nothing plain works. Floors learn round tops; walks get a body-box wall check. The "Pathfinding" overlay lives in `world/autocomplete`'s own ScreenGui.

**Tech Stack:** Luau (TASpectrum 3, src2/), headless mock tests (tests3/), release build tools/release3.sh.

**Spec:** docs/superpowers/specs/2026-12-14-auto-complete-design.md (sections "Changes after dzr tested 3.22", "2. The route search", "6. Techniques")

## Global Constraints

- Conservative Luau (no `+=`, `//`, backtick strings, `continue`, if-expressions); 200 locals per function.
- No network code; executor functions only from docs.projectreal.gg, docs.potassium.pro, sunc.su.
- Planning never freezes the game: everything that runs the sim passes the slice (3 ms a frame from step 1).
- The trajectory line (world/trajectory.lua's own Sim.run calls) must not change: traces and the trajectory suites stay SAME.
- Plain variations first; techniques "only when there is no other way" (a technique edge costs Route.PENALTY.wrap = 3 s extra).
- Overlay text, exact: "Pathfinding." / "Pathfinding.." / "Pathfinding..." looping; above it "Press any key to cancel", or on a phone (Touch.wanted: touch screen, no keyboard) "Tap the screen twice to cancel" (a second tap within 1 s, as Test's quit).
- Never mention or credit an outside script anywhere.
- Preview only: nothing moves the character in this step.

## Review Focus

1. A huge map where every jump fails plainly: the technique tier must not run dozens of sims per floor pair (cap: Recipes.MAX_SIMS per edge) or planning crawls.
2. A climb on a very tall truss (50 studs): the sim's span must cover the climb (time from the height at 0.7 x WalkSpeed), capped so a truss with a ceiling doesn't loop forever.
3. The user's key that cancels planning must not also do its normal job twice (a TASpectrum control key cancels and then still works as usual; nothing else is eaten).
4. A lying-down cylinder (axis horizontal) and a ball: no floor for the ball, a narrow strip for the lying cylinder, never a full box.
5. A walk on one big floor with a pillar standing on it between the arrival point and the takeoff: the wall check refuses that walk (the edge falls back to other moves) instead of drawing the line through the pillar.

Each has a test in the task that owns the code (1, 3 in Tasks 4 / 6; 2 in Task 5; 4 in Task 2; 5 in Task 2).

---

### Task 1: The sim runs scripts

**Files:**
- Modify: `src2/world/trajectory/sim.lua`
- Test: `tests3/test_simscript.lua` (new)

**Interfaces:**
- Produces: `Sim.run(start, input, world, opts)` also accepts `input.script = { seg1, seg2, ... }` with `seg = { t = seconds from the start (ascending, first 0), move = Vector3? (flat direction, length <= 1; nil = no keys), toward = Vector3? (a point: the move is the flat unit direction from the root to it, worked out each frame; wins over move), tap = bool? (Space pressed at the segment's start for Sim.TAP_HOLD), jump = bool? (Space held for the whole segment), face = Vector3? (shift lock: the body faces this flat direction, no AutoRotate) }`. Without `input.script` the old fields work exactly as before. The returned `info` gains `info.wall = true` when a wall stopped horizontal motion at any step, and `info.climbed = true` when a truss was grabbed.
- Where it goes: the frame's segment is picked at the frame start (where `wants` is worked out today, sim.lua ~line 269); `move`, `target`, `wants` and (with `face`) `rot` / `turning` are recomputed from it; nothing else in the step changes.

- [ ] **Step 1: Write the failing test** `tests3/test_simscript.lua` (boot, `local Sim = __T3("world/trajectory/sim")`, `local world = E.trajectory:world()`, floors made of parts at Y = 200 like test_automoves):

```lua
section("a one-segment script = the old input")
-- same start, { move = d, tap = true } vs { script = { { t = 0, move = d, tap = true } } }: every point equal (1e-9)
section("turning in the air")
-- script: t 0 move +X tap; t 0.25 move +Z: the X speed stops growing after 0.25 s and Z grows; final Z > 2
section("letting go of W")
-- t 0 move +X tap; t 0.2 move nil: horizontal travel shorter than the held jump by > 2 studs
section("toward a point")
-- t 0 toward P (off to the side): the flat path bends towards P every frame; ends within 1 stud of P's X/Z on a big floor
section("shift lock face")
-- face = +X while move = +Z: the body's look stays +X (rot.LookVector from info.look) and it still walks +Z
section("info.wall / info.climbed")
-- walking into a wall part: info.wall true; walking into a TrussPart: info.climbed true
```

- [ ] **Step 2: Run** `bash tools/build_test3.sh simscript >/dev/null 2>&1; cd tests3; timeout 600 luau run_simscript.lua | grep -a 'FAIL\|RESULT'`. Expected: FAILs (script ignored).
- [ ] **Step 3: Implement** in sim.lua.
- [ ] **Step 4: Run** simscript, then the trajectory suites unchanged: trajectory, trajforce, trajframes, trajsense, trajstates, trajbeats, trajclear, physics, physicsmore — all `0 failed`. Mutations: segment picked once (not per frame); `face` ignored; `info.wall` never set. Each fails a check.
- [ ] **Step 5: Commit** `git commit -m "Trajectory sim: timed input scripts (for Auto Complete's moves)"` (sim.lua, test_simscript.lua).

### Task 2: Round tops and wall-checked walks

**Files:**
- Modify: `src2/world/auto/floors.lua` (`Floors.of`: Cylinder shapes; `inside` / `nearest` / `gap` honour `f.round`)
- Modify: `src2/world/auto/route.lua` (walk edges and the walk to a takeoff are wall-checked)
- Test: `tests3/test_autofloors.lua`, `tests3/test_autoroute.lua`

**Interfaces:**
- Produces: a floor may have `round = r` (studs): its outline is the circle of radius r around `c` (hu = hv = r). `Floors.of(part)` for `part.Shape == Enum.PartType.Cylinder`: axis = the part's RightVector (Roblox cylinders run along X); axis within 10 degrees of vertical -> a round top at the upper end, `r = math.min(size.Y, size.Z) / 2`; axis horizontal -> a strip along the axis on the top line, half-width `min(size.Y, size.Z) / 2 * Floors.STRIP` (`Floors.STRIP = 0.25`, the top within ~14 degrees); otherwise nil. Ball stays nil.
- Produces: `Route.clearWalk(world, body, from, to) -> bool`: `world.cast` of the body's torso box (box.X - 0.2, box.Y, box.Z - 0.2), centred at root height (`from.Y + ground`), facing the walk, along `to - from`; true when nothing is hit. A walk edge whose p -> q isn't clear is no edge; a move whose walk from the floor's arrival point to its takeoff isn't clear is skipped for that arrival (the search may still reach the floor another way).

- [ ] **Step 1: Write the failing tests.** autofloors section "cylinders": upright cylinder (Size 4, 10, 10, rotated so X is up) -> `f.round == 5`, `Floors.inside(f, c + (4.9, 0, 0))` true, `(4.0, 0, 4.0)` false (outside the circle, inside the box); lying cylinder -> strip half-width 1.25 (Size 10, 10, 10 -> min 10 / 2 * 0.25); ball -> nil; `Floors.gap` between two round floors 12 apart with r 5 each = 2. autoroute section "a block between touching floors": S and G touching, a 2x10x6 block standing on their join -> the route is not "walk,walk" (no line through the block; with nothing else around it's "No way found" for now — wraps come in Task 4); section "a pillar on one floor" (Review Focus 5): big floor, pillar between the start and the edge, a second floor beyond: the route's walks never cross the pillar (every walk leg clear).
- [ ] **Step 2: Run** autofloors and autoroute: FAILs.
- [ ] **Step 3: Implement.** In the mock, cylinders collide as their boxes (svc.lua's casts are box-only): tests that need the round shape test Floors directly, not the sim.
- [ ] **Step 4: Run** autofloors, autoroute, automoves, autocomplete: `0 failed`. Mutations: round ignored in inside; clearWalk always true.
- [ ] **Step 5: Commit** `git commit -m "Auto Complete: round cylinder tops, walks checked for walls"`.

### Task 3: Recipes, plain variations and tight moves

**Files:**
- Create: `src2/world/auto/recipes.lua`
- Modify: `src2/world/auto/moves.lua` (`Moves.check` delegates to `Recipes.find`), `src2/world/auto/route.lua` (steps keep `.script`, `.tight`), `src2/modules.txt` (`world/auto/recipes` after `world/auto/moves`)
- Test: `tests3/test_autorecipes.lua` (new); `tests3/test_automoves.lua` stays green

**Interfaces:**
- Consumes: Task 1's scripts.
- Produces:
  - `Recipes.plain(step, body) -> { recipe, ... }`, `recipe = { p = takeoff (Vector3 on step.from), run = bool (running start at WalkSpeed along the first move), script = { segs }, technique = false, name = string }`. Variations, in this order: the takeoff nearest b (step 1's), the "farther back" takeoff (step 1's retry, now a variation), takeoffs 1.5 and 3 studs to each side along a's edge facing b (kept inside a by Moves.EDGE), each as a running jump holding W towards the landing aim; then a standing jump from the nearest takeoff; then the nearest takeoff letting go of W at 0.15 / 0.25 / 0.35 s (headhitters, short hops). Falls get the same takeoffs with no tap.
  - `Recipes.find(step, body, world, slice, list) -> pts?`: runs the recipes in order through `Sim.run(start, { script = r.script }, world, { time = span, every = 1/60, slice })` (span as step 1: flight + Moves.SIM_SLACK, at most Moves.SIM_TIME) until one lands on b (step 1's landing test); on success sets `step.p`, `step.script`, `step.time`, `step.recipe = r.name`, `step.tight` and returns the points. `step.tight = true` when fewer than `Recipes.EASY = 3` of the recipes tried after the first success also land — run at most 3 more to find out, only for jumps; falls and walks are never tight.
  - `Recipes.MAX_SIMS = 24` per edge (both tiers together).
  - `Moves.check(step, body, world, slice)` = `Recipes.find(step, body, world, slice, Recipes.plain(step, body))`, same return as today.

- [ ] **Step 1: Write the failing test** `tests3/test_autorecipes.lua`:

```lua
section("the takeoff nearest b first")      -- plain 4-stud gap: step.recipe == "near", tight false (all near variations land)
section("a headhitter")                     -- a 6x1x6 block 2 studs over the takeoff area's edge: the running "near" jump hits it and misses;
                                            -- some later variation lands; step.recipe ~= "near"; check the sim points never rise into the block
section("a tight jump")                     -- a gap at 98 % of Moves.reach(body, 0): step.tight == true
section("an easy jump isn't tight")         -- a 2-stud gap: tight == false
section("at most MAX_SIMS sims")            -- an impossible jump: Sim.run called <= Recipes.MAX_SIMS times (count by wrapping Sim.run)
```

- [ ] **Step 2: Run** autorecipes: FAILs (module missing).
- [ ] **Step 3: Implement** recipes.lua and the delegation.
- [ ] **Step 4: Run** autorecipes, automoves, autoroute, autocomplete: `0 failed`. Mutations: no standing / let-go variations (headhitter fails); tight never set; MAX_SIMS ignored.
- [ ] **Step 5: Commit** `git commit -m "Auto Complete: moves as recipes, plain variations, tight moves"`.

### Task 4: Wraps (simple, stickout, around cylinders) and shift lock

**Files:**
- Modify: `src2/world/auto/recipes.lua` (`Recipes.wraps`), `src2/world/auto/moves.lua` (`Moves.link` also offers `kind = "wrap"` for a pair whose straight jump is blocked), `src2/world/auto/route.lua` (`Route.PENALTY.wrap = 3`)
- Test: `tests3/test_autorecipes.lua`, `tests3/test_autoroute.lua`

**Interfaces:**
- Produces: `Recipes.wraps(step, body, blocker) -> { recipe, ... }` (technique = true), tried only after every plain recipe failed and at least one plain run reported `info.wall`. Variations: for each side (left / right of the straight line a -> b) and each corner of the blocker's footprint on that side (the blocker = the part the plain run hit, from `info.wallPart`; Task 1 adds `info.wallPart`), a script: tap at the takeoff, `toward` a point 1 stud out past that corner (the body's half width + 1) until the corner is passed (segment time from the flat distance at WalkSpeed), then `toward` the landing aim on b; each with shift lock off and with shift lock on (`face` = the first segment's direction: the body's narrow side leads). Takeoffs: the nearest and the two 1.5-stud side takeoffs. Ordered by total flat path length; all under the same Recipes.MAX_SIMS cap.
- `Moves.link`: when a plain jump / walk is ruled out but the floors are within `Moves.reach(body, rise) + Recipes.WRAP_EXTRA` (`= 3` studs: going round a corner costs distance) the link is `kind = "wrap"`; walks whose wall check failed (Task 2) become wrap candidates too.

- [ ] **Step 1: Write the failing tests.** autorecipes: section "simple wrap" (picture 2): S and G side by side with a 4x12x4 block standing across their join so S -> G is blocked: the route is "wrap,walk", `step.recipe` starts with "wrap", the sim points go round the block (every point outside the block's box). Section "stickout wrap" (picture 1): a 6-stud plate sticking out from a pillar across the gap at head height: found as a wrap; no point inside the plate. Section "cylinder wrap" (picture 3): the blocker is a Cylinder part standing up (in the mock it collides as its box): found. Section "shift lock": a gap where only the narrow-side-first body fits between the block and a second block 1.6 studs away: the recipe used has `face` set. autoroute section "plain beats technique": with both a 6-stud detour walk and a wrap available, the route walks.
- [ ] **Step 2: Run**: FAILs.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** autorecipes, autoroute, automoves, autocomplete: `0 failed`; mutations: wraps tried without a wall hit; shift lock variation removed (the shift lock section fails); wrap penalty 0 (plain-beats-technique fails).
- [ ] **Step 5: Commit** `git commit -m "Auto Complete: wraps around blocks, stickouts and cylinders, shift lock"`.

### Task 5: Truss climbs

**Files:**
- Modify: `src2/world/auto/moves.lua` (`kind = "climb"` links), `src2/world/auto/recipes.lua` (`Recipes.climb`), `src2/world/auto/route.lua` (`Route.PENALTY.climb = 0.3`)
- Test: `tests3/test_autorecipes.lua`, `tests3/test_autoroute.lua`

**Interfaces:**
- Produces: a floor b with `b.truss` (a TrussPart's top) is linked from any floor a whose gap to it is within `Moves.reach(body, 0)` as `kind = "climb"`, whatever the rise. `Recipes.climb(step, body)`: from the takeoff on a facing the truss's nearest face: walk (gap <= 0.5) or running jump (otherwise) with `toward` the face's middle, W held; span = `(b.y - a.y) / (Sim.CLIMB_K * WalkSpeed) + flight + 1`, at most `Recipes.CLIMB_MAX = 12` s. Lands when the sim ends standing on b (the sim steps over the top: Sim.CLIMB_OVER). Floors next to the truss top are reached from b by the normal moves.
- Review Focus 2: a 50-stud truss climbs within CLIMB_MAX; a truss with a ceiling over its top that can't be stepped onto gives no climb (and no endless sim).

- [ ] **Step 1: Write the failing tests.** autorecipes "climb": start floor, a 2x20x2 TrussPart standing on its edge, target on the truss top: route "climb,walk"; points rise along the truss face; `step.time` about `20 / (0.7 * 16)` + the walk-in (within 0.5 s). autoroute "too far, but a truss": start floor and a goal floor 14 studs away (out of jump reach) at the same height, a truss 2 studs from the start floor whose top is 6 studs above both: the route is climb then a jump / fall to the goal (dzr: "look at the truss and climb it"). "tall truss" 50 studs: found, sim count <= MAX_SIMS. "ceiling over the truss": none.
- [ ] **Step 2: Run**: FAILs.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** autorecipes, autoroute, automoves, autocomplete, trajectory: `0 failed`; mutation: span without the climb time (the tall truss fails).
- [ ] **Step 5: Commit** `git commit -m "Auto Complete: truss climbs"`.

### Task 6: The Pathfinding text and cancelling

**Files:**
- Modify: `src2/world/autocomplete.lua` (overlay in its ScreenGui, cancel listener while planning)
- Test: `tests3/test_autocomplete.lua`

**Interfaces:**
- Produces: while `planning`: a TextLabel "Pathfinding." at the bottom centre (AnchorPoint 0.5, 1; Position UDim2.new(0.5, 0, 1, -40)), its dots 1 -> 2 -> 3 -> 1 every `AutoComplete.DOT_TIME = 0.4` s; a second label above it: "Press any key to cancel", or "Tap the screen twice to cancel" when `Touch.wanted(uis)`. Both gone when planning ends (found, not found, failed, cancelled, cleared, unloaded).
- Cancel: while planning, a keyboard InputBegan (not while typing, any key, also when game processed) cancels: `stop()` and status "Cancelled". On a phone: a tap shows nothing new; a second tap within 1 s cancels. Review Focus 3: the key is not consumed: a TASpectrum control key still does its own job (cancelling only adds the stop).

- [ ] **Step 1: Write the failing tests** in test_autocomplete: "Pathfinding text" (labels exist while planning; texts cycle "Pathfinding." -> ".." -> "..." -> "." over 4 x 0.4 s of mock time; gone after the route is found); "cancel with a key" (InputBegan(Q) -> planning false, status "Cancelled", labels gone); "the Pause key still works" (cancel with the bound Create key while in Idle: Create mode is entered too); "phone" (M touch, no keyboard: hint text; one tap keeps planning, a second within 1 s cancels; two taps 1.5 s apart don't).
- [ ] **Step 2: Run**: FAILs.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** autocomplete, autotab, touch: `0 failed`; mutations: no dot cycling; phone cancel on the first tap.
- [ ] **Step 5: Commit** `git commit -m "Auto Complete: the Pathfinding text and cancelling with a key or a double tap"`.

### Task 7: 3.23

**Files:** `src2/config.lua` (VERSION "3.23", LABEL "V3.23"), `src2/ui/updatelog.lua` (first entry `{ heading = "V3.23", bullets = { "Auto Complete: wraps, stickout and cylinder wraps, headhitters, truss climbs", "Auto Complete: walks checked for walls, round cylinder tops", "Auto Complete: Pathfinding text, any key (or two taps) cancels" } }`), `src2/ui/win/helptext.lua` (the "auto" topic), `README.md`, version pins in tests3/test_bundle, test_help, test_main, test_updatelog, `wow` / `wow1`.

- [ ] **Step 1:** Change the pins in the four tests to 3.23 and run them: FAIL.
- [ ] **Step 2:** Version, update log, help (no line over 330 characters: split paragraphs), README (latest version, the Auto Complete bullet, update log line, history bullet).
- [ ] **Step 3:** `bash tools/release3.sh`; `bash tools/check_release3.sh` -> "OK (wow = wow1 = TASpectrum 3.23)"; `python3 tools/check_readme3.py` OK; the four suites + pages + help pass; full gate in the background `timeout 3600 bash tools/test_all3.sh > ../gate323.log 2>&1` (only the known bench "idle" lines may fail; traces SAME).
- [ ] **Step 4: Commit** `git commit -m "TASpectrum 3.23: version, update log, help, README, release build"`.

### Task 8: Live check (when dzr says the Real MCP is connected)

- Back up TASpectrum/Settings3.json; leave the FPS cap as found.
- Build each of dzr's four cases as a temporary course in the EToH kit test place (at y 300, deleted after): a simple wrap (block across the join), a stickout wrap, an upright cylinder between floors, a headhitter (block over the jump), plus a truss that is the only way up. For each: the preview's route uses the expected move, the line goes round / under the obstacle, and a run of the recipe's script through Humanoid:Move (window not needed) lands where the sim said (studs off).
- Measure planning time and per-frame slice on the 900-block grid again (no worse than 3.22's 6.7 s).
- Check the Pathfinding text and its dots on screen (screenshot), cancel with a key.
- Clean up: settings restored, test parts / files deleted one by one, TASpectrum unloaded.
