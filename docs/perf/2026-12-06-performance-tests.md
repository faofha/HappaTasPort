# Performance tests, 2026-12-06 (TASpectrum V3.13)

Measured live in the Roblox client through Real, 60 FPS cap, practice place, character walking in a slow circle
(Idle, Create recording) or standing (paused). The numbers are the time TASpectrum's own frame handlers take,
in microseconds per frame (1000 us = 1 ms; a 60 FPS frame is 16 667 us). Tool: `tools/live/perfmatrix.lua`.

A real phone was NOT tested: Real only runs on the PC. "Phone" below means the PC with TASpectrum's phone mode
for the trajectory switched on (20 line updates a second). A phone's CPU is several times slower, so expect the
same work to take several times longer there.

## Show Trajectory: the lag fix

Walking straight at 16 studs/s, 180 frames:

| | jump arc behind the character (avg / max) | frames the lines moved |
|---|---|---|
| PC, before | 0.15 / 0.67 studs | 94 of 179 (every 2nd frame) |
| phone, before | 0.35 / 0.93 studs | 53 of 179 |
| PC, after | 0.00 / 0.00 | 179 of 179 |
| phone, after | 0.00 / 0.00 | 179 of 179 |

Cost of the trajectory (us per frame, idle / recording / paused / Test):

| | idle | rec | paused | Test |
|---|---|---|---|---|
| off | 144 | 311 | 425 | 485 |
| on, before | 2255 | 2400 | 445 | 2627 |
| on, after | 2590 | 2793 | 454 | 2751 |
| on, phone, before | 1372 | 1503 | 446 | 1637 |
| on, phone, after | 1586 | 1772 | 476 | 1919 |
| on, 3 s long | 3312 | 3498 | 511 | 3760 |

The fix costs about 0.3 ms a frame (the lines are redrawn every frame). The trajectory is by far the most expensive
setting: 2-3.5 ms a frame on this PC.

## Every other setting (trajectory off)

| setting | idle | rec | paused | Test |
|---|---|---|---|---|
| your settings (NohBoard on, Tasability UI) | 168 | 358 | 484 | 567 |
| NohBoard off | 135 | 323 | 436 | 538 |
| stats panels off | 169 | 358 | 463 | 571 |
| MicroProfiler on | 280 | 478 | 580 | 680 |
| TAS path off | 166 | 354 | 464 | 564 |
| speed hack 0.5, Smooth Slow Motion | 440 | 553 | 464 | 538 |
| speed hack 0.5, no smoothing | 393 | 501 | 451 | 549 |
| Glide Manipulation 100 % | 182 | 363 | 460 | 554 |
| world sync off | 160 | 320 | 308 | 519 |
| replay inputs off | 165 | 342 | 465 | 526 |

All of these stay under 0.7 ms a frame. Render CPU time stayed at 1.9-2.3 ms in every row.

## Many client objects

Anchored parts spun by a script in a "Spinners" folder (client objects), plus loose boxes, around the character:

| | idle | rec | paused | Test |
|---|---|---|---|---|
| 200 COs, sync on | 165 | 1894 | 1208 | 3238 |
| 200 COs, frustum culling off | 167 | 1610 | 1072 | 3043 |
| 200 COs, smooth off | 166 | 635 | 496 | 2444 |
| 200 COs, sync off | 163 | 317 | 326 | 514 |
| 200 COs + trajectory | 2937 | 3196 | 498 | 5835 |
| 1000 COs, sync on | 168 | 731 | 491 | 2980 |
| 1000 COs, frustum culling off | 168 | 724 | 480 | 2998 |
| 1000 COs, smooth off | 169 | 698 | 484 | 2196 |
| 1000 COs, sync off | 168 | 323 | 318 | 527 |
| 1000 COs + trajectory | 2960 | 3429 | 524 | 5718 |

- Idle costs nothing extra with any number of client objects.
- Test playback of many moving client objects costs 2-3 ms a frame: each part's CFrame is written one by one.
- 1000 spread-out parts cost less than 200 close ones while recording: only the ones near / on screen are saved.
- The frame rate stayed at 60.0 FPS with 200 COs and the trajectory on, standing and walking. The first measuring
  window after a settings change sometimes showed one long frame (a hitch, not a lasting drop).

## Ideas, not done

- Trajectory: skip working the line out again while the character is still on the line already drawn (walking
  straight would cost almost nothing).
- Client object playback: move all parts in one `workspace:BulkMoveTo` call instead of one CFrame write each.
