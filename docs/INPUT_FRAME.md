# Canonical Input Frame

## Project-owned contract

The project defines and owns exactly one versioned per-physics-tick gameplay input
contract. Historical input APIs are not runtime compatibility layers.

The frame is JSON-compatible and contains exactly these fields:

```text
format_version: 3
sequence:        0..2147483647
client_tick:     0..2147483647
throttle:        finite 0.0..1.0
brake:           finite 0.0..1.0
steer:           finite -1.0..1.0
weight_transfer: bool
boost:           bool
jump:            bool
reset_request:   bool
shift_up:         bool
shift_down:       bool
transmission_toggle: bool
clutch:          finite 0.0..1.0 (pedal: 0 released, 1 pressed)
handbrake:       finite 0.0..1.0
reverse_select:  bool
```

`weight_transfer` replaces the ambiguous source `drift` name: it requests the
existing short inside-rear unloading pulse, not a handbrake or direct drift mode.
`jump` remains reserved; ramps create physical jumps. `reset_request` is player intent;
offline controller or future host decides whether the reset is allowed.
`shift_up`, `shift_down` and `transmission_toggle` are sequential-drivetrain
intents. `clutch`, `handbrake` and `reverse_select` complete the drivetrain/brake
contract. Simultaneous up/down is invalid.

Source identity, peer ID, transforms, velocity, Flow, build data and authoritative
outcomes never belong in an input frame.

## Construction and validation

Keyboard, arrow keys and gamepad actions are sampled into this frame before
simulation. Replay v1/v2/v3 input is migrated through Replay v4 into separate
throttle/brake axes with neutral newer flags and a fresh local
sequence/tick; replay files do not
become an alternate runtime input shape.

Trusted local construction clamps throttle and brake independently to their
respective ranges. Simultaneous throttle/brake is intentional: ordinary
braking still opposes motion, while the authoritative low-speed first-gear model
may interpret sufficiently strong overlapping pedals as a front-brake burnout.
Imported/network candidates are not clamped: exact keys/types, finite ranges and
boolean fields must validate or the entire frame is rejected and simulation
receives neutral input.

With separate axes, `brake` always opposes current motion. Reverse drive requires
authoritative `R` plus throttle; `reverse_select` is rejected above the configured
direction-lockout speed. This removes signed-throttle/reverse ambiguity.

Steer always describes the physical front-wheel angle. It creates no chassis force
at standstill; once reversing, the signed vehicle speed naturally reverses chassis
yaw so left steer follows a backward-left arc. InputFrame v3 carries transmission
intent but not authoritative gear/RPM; those are host simulation results.

Sequence progression rejects duplicate/stale frames and unreasonable forward
jumps. Sequence is scoped to an input session; the future host tracks the last
accepted sequence/tick per authenticated sender and never trusts a payload peer ID.

## Routing

```text
keyboard / arrows / gamepad ─┐
                              ├─> InputFrame v3 ─> controller ─> pure physics/Flow
validated Replay v4/v3/v2/v1 import ┘

future network candidate -> strict shape + progression + rate checks -> same frame
```

The pure physics module may defensively neutralize an invalid frame, but no
production caller is allowed to rely on missing-field defaults or legacy control
dictionaries.

## Acceptance checks

- Exact shape, finite/range/type and simultaneous-pedal preservation tests pass.
- Duplicate, stale and excessive sequence/tick jumps reject without mutation.
- Keyboard/gamepad action sampling and replay decoding create the same shape.
- Controller telemetry reports sequence, tick, source and rejection diagnostics;
  source is controller routing state, not part of the frame payload.
- Physics marks invalid input as rejected and applies a neutral tick.
- Existing measured physics, Flow, guidance, replay and local scene tests use the
  canonical frame and remain green from a clean copy.
