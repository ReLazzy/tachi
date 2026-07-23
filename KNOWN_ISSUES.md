# Known Issues

## Current project

- The expanded laboratory is still diagnostic. It has material patches, a ramp,
  bumps and tested jump/landing, but not the planned slalom, linked hairpins,
  continuous mountain route or safe-section reset registry. Its current climb,
  crest and descent use separate box colliders; abrupt joins and dark outer
  boundaries can feel like invisible obstacles. The replacement workflow is
  documented in `docs/MOUNTAIN_LEVEL_AUTHORING.md`.
- Current physics coefficients and state thresholds are provisional. The pure
  model covers slope gravity and bounded air/landing recovery but not suspension,
  chassis pitch/roll, deformable sand/snow, deep-water buoyancy, hydroplaning lift,
  tire temperature or 3D chassis contact manifolds. A tested planar kart-pair
  impulse solver exists, but host pair scheduling and snapshots are not connected.
- Burnout heat and launch timing are deterministic and tested, but tire temperature
  is a short normalized gameplay state, not a persistent per-tire thermal/wear
  simulation. Its thresholds and launch reward still need keyboard/gamepad feel
  playtests.
- Keyboard and gamepad share the exact sequenced runtime frame. Keyboard raw
  input now passes through `keyboard_smoothing.gd` (asymmetric rise/fall rates
  from `physics.input_smoothing`), so binary key presses translate into a
  soft-arcade pedal/steer curve. Analog gamepad axes lose only a few frames of
  peak precision; per-device curves and remappable bindings remain future work.
  Weight transfer is a tested 0.32-second impulse rather than a handbrake;
  replay-based feel comparison is still required for final accessibility tuning.
- The complete drivetrain slice is deterministic and tested, but its clutch heat
  and drivetrain stress are normalized gameplay values rather than a component
  wear/temperature simulation. Permanent engine/gearbox damage is disabled; raw
  money shifts create axle shock, temporary torque consequences and stress only.
- Replay v4 records independent pedals, clutch, handbrake and direction intents; Replay v1/v2/v3 are
  import-only and neutralize newer fields. Replay remains prohibited online until host scheduling,
  collision ordering and compatibility are implemented.
- The modular procedural kart, smoke, tire marks, wheel motion, night lighting,
  procedural engine/tire/shift/impact tones and four-camera rig are diagnostic
  presentation. Final model/art, recorded audio, camera
  impact response, and effect profiling remain.
- Physics telemetry intentionally overwrites `physics_latest.jsonl` at the start
  of each run and stops at 4 MiB. Multi-session rotation, opt-out UI, privacy and
  long-term retention settings are not implemented yet.
- Flow coefficients, rank thresholds, and clean-exit boost conversion are a tested
  first tuning pass, not final balance. There is no audio/particle rank feedback,
  trick variety bonus, repetition decay, or Flow Guard yet.
- The workspace is not currently a Git repository, so ignore rules exist but no
  commit-level artifact check can run.
- Final two-machine and 15-minute soak gates require external hardware and remain
  manual future verification.
