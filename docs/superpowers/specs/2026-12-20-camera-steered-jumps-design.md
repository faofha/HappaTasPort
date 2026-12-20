# Auto Complete: camera-steered jumps (threading the gaps)

Status: design, approved approach A. Lodging is out of scope (a later, separate step).

## Intent

Camera-control towers (thin poles and slabs at odd angles, close together) have jumps where no straight line from
the takeoff to the landing is clear: the player curves the jump by turning the camera in the air. Auto Complete
today only tries straight jumps plus one wrap round a single blocker, so in such a tower it finds no route at all.

Measured live (2026-12-20, a buffed Tower of Wigglecore, place 136812102366481, from the pad after jump 2):
Auto Complete found the right next pads and knew they were in jump range, but every simulated straight jump hit a
pole (2x1x2 pad: a 1x18x1 pole 8 of 8; 2x1x5 pad: a 0.5x22x0.5 pole 9 of 9), and the wrap had no wall end to go
round. Every floor of that tower ended "No way found" with 0 moves tried.

Goal: Auto Complete plans and follows curved jumps through several blockers, with a camera that turns the way a
person turns it. The same camera-path piece is later used for the human-looking wallhop flick and wallwalks.

## Goals

- A jump whose straight line is blocked by one or more parts is planned as a curved path through the gaps.
- Any keys are allowed (W / A / S / D in any combination, Space); the camera must look human.
- The simulation plays exactly what the follower will play (same camera curve, same keys each frame), so a jump
  that lands in the simulation lands live.
- Camera curves are set in seconds, so a route plays the same at 60 and 240 FPS.

## Non-goals

- Lodging (wedging between poles on purpose). Not used now; it comes last, after a live check of whether the
  simulation wedges the way Roblox does.
- The wallhop flick and wallwalk changes themselves (they reuse the camera piece later).
- Master's Difficulty Chart Obby (on hold).

## Anti-goals

- A camera that snaps or turns at a constant rate (robotic). Today's follower turns at a constant 360 deg/s.
- A curved jump that lands in the simulation and misses live because the follower's keys or camera differ.
- Planning so slow a floor takes minutes.

## How a person's camera moves (measured from dzr's TASes, 2026-12)

- Turns are smooth start-stop sweeps: speed rises and falls like a bell, no overshoot (minimum-jerk shape:
  s(u) = 10u^3 - 15u^4 + 6u^5).
- Curve / wall-end wraps: 85 deg over 0.6 s, 160 - 200 deg over 0.6 - 0.8 s, peak ~9 deg a frame at 60 FPS.
- Wigglecore slalom (first person, 120 FPS): 18 - 44 deg in 0.09 - 0.27 s, 116 deg in 0.3 s, one fast 79 deg in
  0.04 s; the sweep starts about 0.1 s before the direction is needed.
- Wallhop flick: left 50 - 70 deg in 0.05 - 0.08 s, back right more slowly in 5 - 6 frames (for later).

## Approaches considered

- **A. Thread the gaps, then check in the simulation (picked).** Grow each blocker's footprint by half the body's
  width, find the few shortest polylines from takeoff to landing between them, turn each into a camera-and-keys
  script, run it in the simulation, keep the first that lands; nudge the waypoints and retry when it clips. It is
  today's wrap (one blocker, its corners as waypoints) generalised to many blockers. Few simulations a jump.
- **B. Random steering.** Random turn schedules tried in the simulation. No geometry needed but hundreds of
  simulations a jump (today's cap is 24). Kept only as a possible last resort, not built now.
- **C. Steer live while following.** No guarantee of landing; a miss replans mid-air. Rejected.

dzr picked A; any keys allowed, camera must look human; lodging last.

## Design

### 1. Gap paths (new: world/auto/gaps.lua)

- Input: takeoff floor a, landing floor b, the straight takeoff point p and aim q, body, world.
- Blockers: the parts the straight jump's sweep would hit, gathered from the world inside the flight's box
  (takeoff to landing, the body's height range during the flight). Each blocker's footprint is its top-view
  outline (rotated rectangle; cylinders and balls as their bounding rectangle), grown by Recipes.CLEAR.
- Only blockers that overlap the body's height somewhere during the flight count (a low slab the jump passes over
  is not a blocker).
- Path: a shortest path in the plane through the grown footprints' corners (a visibility graph: p, q and every
  corner; an edge where the straight segment crosses no grown footprint). Return the K shortest distinct paths
  (K = 3), each no longer than a running jump flies (M.reach, as the wrap does).
- Grown footprints that overlap each other close that gap (the body can't fit).

### 2. Camera plan (new: world/auto/camplan.lua)

- From a polyline, the camera's yaw as a function of time: for each corner, a minimum-jerk sweep from the current
  heading to the next leg's heading, starting LEAD = 0.1 s before the corner is reached, lasting
  0.15 s + 0.0055 s a degree (90 deg ~ 0.5 s), capped so it ends before the next corner's sweep starts (shorter
  sweeps when the corners are close: Wigglecore's 0.04 - 0.3 s).
- Pitch stays where it is (the follower doesn't move it for these jumps).
- Pure function of time: `CamPlan.yaw(plan, t)`; the same table is used by the simulation and the follower.

### 3. Keys from camera and path

- Each simulation step: wanted walk direction = toward the next waypoint (as `toward` today). Keys = the nearest
  of the 8 W / A / S / D directions around the camera's yaw at that moment (Sim.keysFor with face = camera yaw).
  The walk is that key direction (Sim.keyDir), not the exact wanted one.
- So the camera does most of the steering and the keys fill the rest in 45-degree steps, like a person.
- Script entries get a `cam` field (the camera plan) instead of `face`; the simulation reads the yaw from it each
  step. Without `cam` nothing changes (old scripts, old tests).

### 4. Recipes

- New tier Recipes.threads(step, body, world, blockers): one recipe per gap path (and the takeoff variations
  WRAP_SIDES along a's edge), name "thread", technique = true, kind shown as "wrap" in the path display.
- Recipes.find tries it when the plain recipes miss and something was in the way, before / instead of today's
  single-blocker wrap (the wrap is the 1-blocker case of a thread; keep the wrap only if the tests show it lands
  cases threads don't).
- Retry on a clip: move the waypoint next to the part that was hit 0.3 studs further out, at most 2 retries a path.
- Counts against Recipes.MAX_SIMS (24 a move).

### 5. Follower

- Drive plays a thread step from the script: camera yaw from CamPlan.yaw(plan, t) every frame (not Pilot's
  constant-rate turn), keys from the same rule as the simulation, Space as scripted.
- The time t is the move's own clock (seconds since takeoff), so frame rate doesn't change the path.
- A thread is tight (Recipes.tighten): the follower lines up on the takeoff first, as for wraps.

### 6. Search budget

- Wigglecore floors are ~110 studs high with many small pads: today's Route.TIME_LIMIT (2 s of planning) and
  PATIENCE (200 sims) may stop the search early. Measure live on dzr's tower; raise only if needed, and say so.

## Testing

- Headless (tests3): a cage of thin poles where the straight jump hits a pole and one threaded path exists: the
  route is found, its jump is a thread, the simulated path clears every pole, lands on the pad. A cage with no gap
  wide enough: no thread. Camera plan: minimum-jerk shape (no overshoot, speed zero at both ends), sweep lengths,
  LEAD; same yaw at 60 and 240 FPS steps. Simulation and follower give the same keys frame by frame.
- Live (Real connected): dzr's buffed Wigglecore, floors after jump 2, floor by floor; report each floor's result,
  the moves tried, and where it stopped. Read-only toward dzr's game (TASpectrum test copy only, nothing changed).

## Calls made in writing this (check these)

- Shift lock off for threads: the character turns to its walk direction, as in today's plain wrap; shift lock only
  if a thread needs the torso turned sideways to fit (not built now).
- K = 3 paths a jump, LEAD 0.1 s, sweep 0.15 s + 0.0055 s a degree (from the human-mouse file and the TASes).
- Pitch untouched during threads.

## Left to the builder

- Exact blocker gathering (overlap query vs. map parts), the visibility-graph code, K-shortest paths method.
- Whether the single-blocker wrap stays.
- Budget numbers after the live measurement.
