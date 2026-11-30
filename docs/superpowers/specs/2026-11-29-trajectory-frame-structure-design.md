# Show Trajectory on Roblox's frame structure (design)

Date: 2026-11-29. Asked by dzr: make the trajectory "perfect like the speed hack", using what Eternal Obbying's
`Physics/Eras/Mid2026` folder shows. dzr picked approach A (rebuild the predictor on that structure) over B (a whole
own physics engine), because B takes far longer.

## Why

Show Trajectory draws where the character will go: green with the keys held, red if it jumps now. Today's predictor
(`src2/world/trajectory/sim.lua`) is one 370-line step loop built from live measurements plus case-by-case fixes
(wedge tops, truss hops, slope edges, landing). It is close but still wrong in cases dzr keeps finding, and it is wrong
differently at different frame rates. The speed hack became exact once it followed how Roblox really runs a frame;
the trajectory should get the same treatment.

## What Eternal Obbying's Mid2026 era shows

Eternal Obbying (EO) replicates Roblox's physics in Luau. Its trajectory is exact because it runs its own engine, which
can save the world, step ahead and restore it. HappaTAS runs on Roblox's own physics, which can't be stepped ahead, so
it needs a model. Mid2026 is exactly that model of Roblox's character. Read in the decompiled save (2026-11-29):

- **Two clocks.** Roblox works the humanoid out once per rendered frame (`frameStage`: sensors, timers, the state
  table, the controller's targets) on that frame's first physics step, with dt = the frame's steps x 1/240. Forces and
  motion then run on every 1/240 s step (`forceStage`, `_Assembly.step`) towards those fixed targets. At 60 FPS the
  targets change every 4 steps, at 240 FPS every step: the same keys give different paths. Today's predictor does
  almost everything per step and handles the frame rate only for re-grabbing a truss.
- **The state table** (`_States.lua`): Roblox's 17 states x 18 events. Each frame: if the floor sensor found a floor,
  timeOffFloor = 0; timer -= dt; timeOffFloor += dt; then the events in a fixed order (LostAllHealth, LostNeck,
  Jumped, Sit, NotSit, PlatformStand, NotPlatformStand, Tipped, Upright, Ladder, NoLadder, NoFloor, OffFloorGrace,
  TouchedFloor, JumpFinished, TimerDone, Buoyancy, NoBuoyancy); the first true event with a target state changes the
  state: at most one change a frame. A change resets the controller and runs the sensors again. The rows HappaTAS needs:
  - Running: Jumped -> Jumping, Ladder -> Climbing, OffFloorGrace (timeOffFloor > 0.125) -> Freefall.
  - Jumping: NoFloor, OffFloorGrace, JumpFinished or its 0.5 s timer -> Freefall.
  - Freefall: Ladder -> Climbing, TouchedFloor (a floor and not moving up relative to it) -> Landed.
  - Landed: OffFloorGrace -> Freefall, its 0.05 s timer -> Running (no jump from Landed).
  - Climbing: Jumped -> Jumping, NoLadder -> Running.
  - Jumped counts only while timeOffFloor <= 0.13, with JumpPower > 0, and not on a floor steeper than MaxSlopeAngle.
- **The floor sensor** (`_Floor.lua`): rays down from the torso, first 5 along its front-back line (offsets 0, +-1,
  +-2), then, if none of the first 3 hit, 4 at the corners (inset 0.4); the floor point and normal are the averages
  of the hits; the ray length grows with the floor's tilt (EXTRA_FLOOR_PERCENT 30). Target height = average floor
  height + hip height. A ceiling check on the jump.
- **The ladder sensor** (`_Ladder.lua`): runs every frame while Climbing or in Freefall, every 2nd frame otherwise (a
  countdown); reach 1.5 x 0.7 (R6), rays every 1/7 stud, facing limit -0.2, climbing 0.7 x WalkSpeed; a jump off a
  truss goes along the ladder's jump direction.
- **The controller** (`_Controllers.lua`), per frame: the walking target (move direction x WalkSpeed), projected onto
  the floor; on a floor steeper than MaxSlopeAngle the part up the slope is cancelled; a step-up adds upward speed
  in Running (STEP_UP_HEIGHT 0.8); the acceleration limit = floor friction x mass x gravity (143 in the air). Per step:
  Running / Landed / Climbing push the horizontal speed by MOVE_P 150 x the gap per second (62.5 % a step) within the
  limit and hold the height with a spring (HIP_P 3000, HIP_D 110) that only pushes up; Jumping sets the speed along the
  jump direction to JumpPower x 1.06 in one step until a step starts there (then JumpFinished); Freefall steers
  towards the walking target within 143.
- **The numbers already match** HappaTAS's live measurements: landing spring 3011 / 110.27 (EO 3000 / 110), jump 1.06,
  air cap 143, coyote 0.13, truss reach 1.5 x 0.7. What differs is the structure, not the constants.

## Goals

- The green and red lines follow Roblox's frame structure at the player's real frame rate (60, 144, 165, 240 FPS and
  uneven frames), with Roblox's state table, sensors and controller, so every situation the current code patches
  (wedge tops, slope edges, landings, coyote time, truss grabs and hops, ceilings) comes out of the same rules.
- Same results as today wherever today is right; better where it isn't. Measured live at 60 and 240 FPS.
- Keeps working with the world as it is now: any part shape (through Roblox's raycasts), moving parts and client
  objects, bounce pads, jump launchers, conveyors.

## Non-goals

- Exact contact physics against edges and between bodies (that needs approach B's solver). Walls, ceilings and edges
  keep using Roblox's raycasts / blockcasts, as today.
- Swimming, sitting, ragdoll, falling down, platform standing, R15-specific sensors (HappaTAS's glide and EToH work
  is R6). These states end the line as today.
- Pushing loose parts (the Pushing Platform): the line keeps treating them as moving parts it can't push.

## Anti-goals

- No Eternal Obbying code in HappaTAS. Their scripts are a decompiled save of another developer's game and HappaTAS
  is a public repository: HappaTAS's predictor is written from the rules and numbers above, in its own code, as was
  done for the speed hack. Nothing is pasted, translated line by line or shipped from those files.
- No frame-time regression that the player feels: the prediction stays inside today's per-frame time budget (the
  deadline that cuts the line), and the Inspector's numbers / bench stay comparable.

## Approaches (picked: A)

- **A. Rebuild the predictor on Roblox's frame structure (picked).** A per-frame stage (sensors, timers, state table,
  controller targets) and a per-step stage (forces, motion), with the world from Roblox's raycasts. About 1,500 -
  2,500 lines replacing `sim.lua`. Right at every frame rate and in most cases exact; edge contacts stay approximate.
- **B. A whole own engine (rejected).** EO's contact solver, collision shapes and rig as well: exact against edges
  too, but 15,000 - 25,000 lines and thousands of steps a frame for the line, likely too slow. dzr: "the whole engine
  will take longer".
- **C. Keep patching today's loop (not offered).** Each fix found live, one at a time: the way it went so far; the
  frame-rate errors stay.

## Design

### Modules (in `src2/world/trajectory/`, replacing the inside of `sim.lua`)

- `states.lua`: the state table for the states HappaTAS predicts (Running, Jumping, Freefall, Landed, Climbing; any
  other state stops the line), the event order, the two timers (state timer, timeOffFloor) and the rule "at most one
  change a frame, a change resets the controller and senses again".
- `sense.lua`: the floor sensor (the 5 + 4 ray layout, averages, the tilt-scaled ray length, hip height), the ladder
  sensor (with its every-2nd-frame countdown outside Climbing / Freefall) and the ceiling check, all through the
  existing `world.ray` / `world.cast` (so moving parts, client objects and every part shape keep working).
- `control.lua`: the per-frame targets: walking target, its projection onto the floor, the steep-slope cancel, the
  step-up, the target height, the acceleration limit from the floor's material.
- `force.lua`: the per-step forces for Running / Landed / Climbing, Jumping and Freefall (gravity from
  `workspace.Gravity`, clamped to 1000 as today).
- `sim.lua`: the loop. `Sim.run(start, input, world, opts)` keeps its signature and result (points every `opts.every`
  s, `info.jumped`, `info.cut`), so `trajectory.lua` and the drawing don't change. Each predicted frame: the frame
  stage once, then `stepsPerFrame` physics steps, each: forces, semi-implicit motion (velocity first, then position:
  Roblox's order, already measured), walls / floors / ceilings through the world casts, kit effects (bounce pads,
  launchers, conveyors) as today.

### The frame rate

`trajectory.lua` already measures the client's frame rate (`self.spf`, steps per frame). The prediction uses Roblox's
own step count per frame: whole 1/240 s steps with the remainder carried over (EO's `_Stepper.stepsRequired`: the
same rule HappaTAS's speed hack measured: "PostSimulation dt = whole steps"). Uneven frames (165 FPS: 1 or 2 steps in
turn) come out of the carry. A frame with no step runs no frame stage, as live (a frame without a physics step has no
PreAnimation).

### The start state

What the predictor starts from is read the way it is today (position, velocity, state, timers, the truss, the
landing), plus the two things the new loop needs: the humanoid's current state and timer, and the ladder sensor's
countdown phase. Where the game hides one (the timer), it is tracked by HappaTAS from the state changes it sees, as
the coyote timer already is for the speed hack.

### What stays

`trajectory.lua` (the world: Roblox raycasts, moving parts and client objects at the predicted time, kit effects,
the start state, budgets, drawing, settings) and `draw.lua` stay as they are except for the start-state additions.

## Verification

- **Headless:** the mock (`tests/mock`) gets the same two clocks (the humanoid worked out once per frame, forces per
  step) so the existing trajectory suite (309 checks) runs against it at 60, 144 and 240 FPS; each module gets its own
  suite (state table rows and event order, sensor ray layout, controller targets, forces); every fix
  mutation-checked; bench: the prediction's cost per frame stays within today's.
- **Live (Real MCP, EToH kit test place), at 60 and 240 FPS:** for each case the predicted path against the real one
  step by step: standing jump, running jump, walk off a ledge (coyote), jump at the last coyote frame, landing and the
  jump after Landed, up and off a wedge, a 45 degree slope edge, a truss: climb, jump off, re-grab close to it, a
  ceiling, a bounce pad, a jump launcher. Proposed target: the line within 0.1 stud of the real path over the first
  second (within one physics step's travel at the moment of a state change), at both frame rates.

## Left to the builder

The module boundaries above may merge or split where the 200-locals limit or the hot loop needs it; exact sensor
offsets (the ray spacing along the torso) are confirmed live before they are trusted; when a live measurement
disagrees with what EO's era shows, the live measurement wins and is noted in the code.
