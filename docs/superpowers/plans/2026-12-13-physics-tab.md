# Physics Tab Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Physics tab in both interfaces that holds the character's walk speed, jump power, gravity, hip height,
max slope angle, auto rotate, friction and density, saved in the run on the frames where they change.

**Architecture:** The values are settings rows (section "Physics") so both interfaces draw them from the schema. A
world plugin `world/physics.lua` applies the values in use every frame before physics, remembers the game's own
values to put back, writes a `Phys` list entry on frames where the values in use change, and on show / unpause /
Test takes the run's values for that frame. The two interfaces get a Physics tab built from their own settings row
builders, limited to the Physics section, plus a Reset button.

**Tech Stack:** Luau (src2 modules bundled by tools/build3.sh), headless mock tests (tests3/, `luau`).

**Spec:** `docs/superpowers/specs/2026-12-13-physics-tab-design.md`

## Global Constraints

- Conservative Luau syntax: no `+=`, `//`, backtick strings, `continue`, if-expressions.
- Keep each file's line endings (CRLF / LF).
- Defaults: Walk Speed 16, Jump Power 50, Gravity 196.2, Hip Height 2, Max Slope Angle 89, Auto Rotate on,
  Friction 0.3, Density 0.7; every switch off by default.
- Off = the game's value is untouched; on = held every frame; turning off / Reset / Unload puts back the game's value.
- Older run files load as runs with no physics changes.
- Version 3.16, update log entry `{ heading = "V3.16", bullets = { "Physics tab" } }`.

## Review Focus

1. A respawn while values are held: the new humanoid gets the held values; the old humanoid's originals aren't put
   on the new one (test in Task 2).
2. A game script writing WalkSpeed while it is held: the held value wins the next frame; while off, the game's write
   stays (test in Task 2).
3. Going back to a frame before any physics change and unpausing: every value goes back to the game's own (test in
   Task 3).
4. Saving and loading a run with physics changes: the entries survive the file (test in Task 3).
5. Unload with values held: the game's values come back, gravity included (test in Task 2).

---

### Task 1: Settings rows

**Files:** Modify `src2/engine/settings.lua`; Test `tests3/test_physics.lua` (new).

**Interfaces — Produces:** settings keys (section "Physics", no V2 name):
`physWalkSpeedOn` / `physWalkSpeed` (0..1000), `physJumpPowerOn` / `physJumpPower` (0..1000), `physGravityOn` /
`physGravity` (0..1000, workspace.Gravity clamps at 1000), `physHipHeightOn` / `physHipHeight` (-10..50),
`physMaxSlopeOn` / `physMaxSlope` (0..89), `physAutoRotateOn` / `physAutoRotate` (toggle, 1), `physFrictionOn` /
`physFriction` (0..2), `physDensityOn` / `physDensity` (0.01..100). `Physics.KEYS` = the eight base names in that
order. Names shown: "Walk Speed", "Walk Speed Value", ... (NAMES table). The rows carry `physics = true`; the
Settings pages of both interfaces skip them (TSettings.shown, SettingsRows shownHere).

- [ ] Test: every key exists with its default; the Tasability settings page and HappaTAS Settings tab don't list them.
- [ ] Run, see it fail; add the rows; run, pass; commit.

### Task 2: world/physics.lua — hold and put back

**Files:** Create `src2/world/physics.lua`; Modify `src2/main.lua` (E.physics plugin after E.time), `src2/modules.txt`;
Test `tests3/test_physics.lua`.

**Interfaces — Produces:** `Physics.new(E)`; `E.physics:values()` -> table of the values in use (only the on ones,
fields ws, jp, g, hh, ms, ar, fr, de); `E.physics:apply(vals)` holds exactly those (others put back);
`E.physics:reset()` turns every switch off. Applies in `onPreSimulation`; humanoid originals per humanoid (weak
keys), gravity original once; friction / density through CustomPhysicalProperties on the character's BaseParts
(original property per part, nil put back as nil). Jump Power on sets UseJumpPower = true (put back after).

- [ ] Tests: on -> held after a game write; off -> game value back and a later game write stays; respawn gets the
      held values; Unload puts everything back (gravity too); Reset turns all off.
- [ ] Run, fail; implement; run, pass; mutation-check the put-back; commit.

### Task 3: In the run

**Files:** Modify `src2/world/physics.lua`; Test `tests3/test_physics.lua`.

**Interfaces — Consumes:** plugin hooks `begin(tl, i)`, `onShowFrame(tl, i)`, `onRestoreUnpause(tl, i)`,
`onPlayTo(tl, f)`, `onEndPlayback()`, `onDataChanged()`, `onCut(tl, f)`. **Produces:** list column
`Phys` (`{ key = "Phys", keep = true }`): on frame i the table of values in use when it differs from frame i-1's
(an empty table = none); `Physics.at(tl, i)` = the values in use on frame i (last entry at or before i, nil = none),
cached by the last lookup.

- [ ] Tests: recording with a change at frame 30 -> entry only on 1 (if any on) and 30; paused on frame 10 -> the
      frame's values held and the settings show them; unpause there -> recording goes on with them; going back
      before any entry -> all off and the game's values; Test applies frame by frame; save + load keeps the entries.
- [ ] Run, fail; implement; run, pass; mutation-check; commit.

### Task 4: The Physics tab (both interfaces)

**Files:** Modify `src2/ui/compact/compact.lua` (TABS + "physics"), `src2/ui/compact/settings.lua`
(`TSettings.build(cp, opts)`: opts.page, opts.sections, opts.reset), `src2/ui/classic/tree.lua` (PhysicsToggle +
PhysicsFrame, 6 tabs of 400/6 px; touch: 5 of 80), `src2/ui/classic/classic.lua` (TABS), `src2/ui/classic/settingsrows.lua`
(`SettingsRows.build(classic, opts)`: list path + filter), a Reset button in each that calls `E.physics:reset()`;
Test `tests3/test_physicstab.lua`.

- [ ] Tests: each interface has the tab; it lists the 16 Physics rows and a Reset button; switching a row changes the
      setting; Reset turns them off; the existing tab tests (classictree, tasability suites) still pass.
- [ ] Run, fail; implement; run, pass; commit.

### Task 5: Version, docs, release

**Files:** `src2/config.lua` (3.16), `src2/ui/updatelog.lua`, version tests (bundle, help, main, updatelog), README,
help text for the tab; `bash tools/release3.sh`.

- [ ] Full gate `timeout 3600 bash tools/test_all3.sh` (only the known idle bench lines may be slower); live check in
      the EToH kit test place (walk speed / gravity / jump held against a booster, going back, Test, save / load).
- [ ] Commit; ask dzr before a new PR.
