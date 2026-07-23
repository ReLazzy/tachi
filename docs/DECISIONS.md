# Project Decisions

Only decisions that still constrain current or future implementation are kept
here. Detailed subsystem behavior belongs in the linked topic documents.

## Technical baseline

- Godot 4.7.1, GDScript and GL Compatibility are the supported baseline.
- Runtime scripts must parse without an editor-generated `.godot` class cache.
- Stable composition belongs in reusable scenes; physics and scoring math stay in
  isolated deterministic modules.

## Authority and trust

- A future host owns builds, movement, collisions, resets, score and race state.
- Clients submit bounded sequenced input and may predict locally; they never submit
  authoritative transforms or final outcomes.
- Sender identity comes from the transport, never from an input payload.
- Imported replay and future network data reject invalid shape, type, size,
  finiteness, range and progression instead of silently clamping hostile values.

See [NETWORKING.md](NETWORKING.md) and [INPUT_FRAME.md](INPUT_FRAME.md).

## Vehicle simulation

- The kart uses one continuous planar axle/slip simulation. `GRIP`, `ROTATION`,
  `CONTROLLED_SLIDE`, `OVERROTATION` and `SPIN_RECOVERY` are derived states, not
  separate movement implementations.
- Weight transfer is a short inside-rear unloading pulse, not a handbrake and not
  a command to enter drift.
- The baseline kart has a six-speed sequential drivetrain. It starts in automatic
  mode for accessibility; mode/shift/clutch/handbrake/direction are authoritative
  InputFrame v3 intents with drivetrain state in simulation snapshots.
- Six forward ratios plus `R`/`N`, dynamic clutch coupling/stall, engine braking,
  deterministic unsafe-downshift stress and a separate rear parking/handbrake are
  implemented. Reverse is a deliberate recovery feature rather
  than a claim about FIA KZ hardware. See
  [TRANSMISSION_BRAKES_MODEL.md](TRANSMISSION_BRAKES_MODEL.md).
- Current coefficients are provisional. Change one mechanism at a time and compare
  fixed input replays before accepting a new ruleset.

See [PHYSICS_IMPROVEMENTS.md](PHYSICS_IMPROVEMENTS.md).

## Flow and boost

- Flow observes physical outcomes and never creates a drift or changes tire force.
- Quality combines speed, angle, rear saturation, yaw stability, throttle balance
  and countersteer. The drift stat cannot directly multiply points.
- A sufficiently long clean exit converts bounded chain quality into boost charge;
  boost remains an explicit input and consumes earned charge.

## Canonical input

- Keyboard, gamepad, replay, future bot drivers, prediction and host validation use
  one project-owned versioned input frame.
- The frame has separate throttle/brake, steer, weight transfer, boost, reserved
  jump and reset intent plus monotonic sequence/client tick.
- The payload contains no peer identity, transform, velocity, build, Flow or other
  authoritative result.

## Replay and telemetry

- Replay is an offline input-only regression tool, not competitive proof.
- Replay v4 stores independent pedals plus boost, clutch, handbrake and transmission
  intents and decodes into fresh canonical input frames before simulation. Replay v1/v2/v3 are import-only
  and migrate safely.
- Telemetry is diagnostic output only and never feeds gameplay decisions.

## Terrain and environment

- Geometry/contact, base material and environment are independent contracts.
- Weather modifies each material through its own response. Time of day affects
  handling only through explicit temperature/wetness/freezing, never by a hidden
  grip bonus.
- Ramps create airborne state through collision geometry. Players cannot submit a
  handling/contact state in input.
- Weather and time are future host-owned session state and are part of replay
  compatibility metadata.

## Presentation

- Kart model, cameras, HUD, smoke, marks, lights and audio read simulation output;
  they cannot mutate authoritative state.
- The driving guide is contextual and visible only during physical drift entry,
  hold or danger states.
- The F1 feel lab changes bounded runtime copies and never mutates canonical data.

## Scope order

- Build selection, complete lab routing and host-authoritative LAN foundations come
  before race systems, items, progression or content distribution.
- A bot can become another input-frame producer after route/navigation metadata
  exists. Full bots remain behind the host-simulation boundary.
