# Physics tab (TASpectrum 3.16): short design

Approved by dzr 2026-12-13 ("yes" to the design below).

## Intent

A tab where the player's physics can be changed while playing and recording: walk speed, jump power, gravity and
more. For trying routes and tricks with different movement, or copying another game's physics. The changes are
part of the run, so going back to a frame brings back the values that were in use on it, and Test uses them too.

## What dzr sees

- A **Physics** tab in both interfaces: HappaTAS (a button in the main menu, next to Settings) and Tasability (a
  PHYSICS tab next to SETTINGS).
- One row per value: a switch and a value box. Off = the game's own value is left alone. On = the value is held
  every frame (a booster or other game script can't change it while it is on).
  - Walk Speed (default 16), Jump Power (50; uses JumpPower while on), Gravity (196.2), Hip Height (2),
    Max Slope Angle (89), Auto Rotate (on / off), Friction (0.3), Density (0.7).
- A **Reset** button: every switch off, the game's own values back.

## Rules

- The values in use are saved in the run on the frames where they change (a list column, `Phys`, saved in the
  file; older files load as runs with no physics changes).
- Paused on a frame or unpausing from it: the values the run had on that frame are put back, and the tab shows
  them. Test applies the run's values frame by frame. Idle uses the tab's values.
- Turning a value off puts back the value the game had before TASpectrum held it (remembered per humanoid; gravity
  once for the workspace). Unload does the same.
- Friction / density: CustomPhysicalProperties on the character's parts (other properties kept from the part's
  current properties).
- The speed hack (exact slow motion, Frame Step) changes no physics values now, so it works on top unchanged.

## Approaches

1. **Settings rows + a physics module that applies them and records changes (picked).** The values live in the
   settings store (section "Physics", shown only in the new tab), so both interfaces build their rows from the same
   schema. A world module applies them each frame and writes a `Phys` entry on change frames.
2. A plain live override (settings only, nothing in the run): simpler, but going back and unpausing would keep the
   latest values, not the frame's; dzr picked "part of the run".
3. Recording every humanoid value every frame whether changed or not: bigger files for no gain.

## Left to the builder

Exact layout of the rows in each interface (follow each interface's own settings rows), the column's file key,
when in the frame values are applied (before physics), test file names.
