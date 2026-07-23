# Gameplay

## Current status

A playable first slice is implemented. The local kart runs the same pure 60 Hz
hybrid model used by tests, detects seven material surfaces through collision
metadata, composes rain/snow/freezing response, traverses slopes and ramps, resets
safely, and exposes handling telemetry. The current scene remains a tuning pad,
not the complete route described below.

## Laboratory handling target

The kart controller is arcade-first: responsive acceleration/braking/reverse,
speed-sensitive steering, stable landing, safe reset, readable surface response,
and controlled drift without simulation-level tire complexity.

Steering at zero speed changes the front-wheel angle but cannot create chassis
velocity or yaw. In reverse, the same physical wheel angle produces the opposite
chassis rotation: steering left backs the kart along a leftward arc while its nose
swings right. Reverse uses bounded low-speed kinematic assistance rather than the
forward drift model, so parking movement remains predictable.

The drift model uses front/rear slip angles to create separate lateral forces;
drive torque can
saturate the rear axle; countersteering and throttle balance control rotation.
Useful drifts require speed, real body angle, rear saturation, countersteer, and a
bounded throttle window. This is implemented and tested: sustained over-throttle
first raises a visible warning and then adds a bounded destabilizing yaw moment
that can produce overrotation. Flow accumulates only while the physical state is
`CONTROLLED_SLIDE`. Its D–SSS style rank, combo, quality and score are visible;
a clean exit converts chain quality into bounded boost charge, spent with `E`.

Rear drive can initiate power oversteer with throttle alone; this is intentional,
but holding full gas raises exposure, reduces Flow quality and eventually
overrotates. The throttle guide is hidden in ordinary grip. During physical entry,
hold, or danger it computes a moving target from speed, angle, slip, saturation,
yaw, surface, exposure, throttle, and countersteer; green throttle alone cannot
guarantee quality.
Shift/Space is not a handbrake: a tap produces a 0.32-second inside-rear-unloading
impulse at turn-in. Holding it decays automatically, so skilled initiation through
brake/lift/throttle timing remains possible without a separate drift mode.

The detailed revision adds combined tire grip and a simplified solid-rear-axle /
inside-wheel-unloading model so it behaves like a kart rather than a small car.
Drift remains a derived physical state, not a separate force mode. See
[PHYSICS_IMPROVEMENTS.md](PHYSICS_IMPROVEMENTS.md).

## Vehicle/surface effects

Weight, acceleration, top speed, grip, handling, and drift are the first public
stats. Each now has a monotonic focused simulation check. Asphalt and gravel
modify speed, grip, drag, braking, stability and Flow through collision
`surface_id` metadata. Asphalt, gravel, mud, sand, packed snow, ice and shallow
water are distinct canonical materials. Weather and temperature modify their
validated responses without becoming new surface IDs.

Rear drive is now traction-limited: loose sand and snow turn excess requested
torque into progressive wheelspin instead of receiving asphalt acceleration. Ice
and shallow water sharply reduce steering/braking and preserve inertial sideslip;
water additionally adds strong drag. The DRIVE HUD names a non-asphalt surface and
explains its immediate handling consequence, while DATA exposes drive slip.

The base kart now has `R/N/1–6`, ratio-derived RPM/wheel leverage, a dynamic
assisted clutch, engine braking, redline/mechanical limit, money-shift axle
shock/stress. Transmission control is a **single sequence** `R ↔ N ↔ 1 ↔ 2 ↔ 3
↔ 4 ↔ 5 ↔ 6`: `Q` walks the gear toward R, `E` walks toward 6. The retired
`V` reverse toggle, `G` mode cycle, `Q` clutch pedal and `B` handbrake are
gone. Automatic mode is the default accessibility path; **F4** toggles a single
manual mode where the player holds gears themselves. **Auto-reverse:** at rest
in a forward gear, holding the service brake ≥ 0.25 s emits a one-shot
`shift_down`, walking through N into R; holding throttle in R does the mirror
walk back to 1. **Space is the drift button**: tap it for the 0.32-second
weight-transfer impulse, or hold it past ~150 ms to gradually engage the
handbrake (rear-lock stop / e-brake initiation). **F** spends earned boost.
In first gear near rest, overlapping throttle/service-brake creates a
rear-wheel burnout; releasing the brake in its visible timing band gives a
short prepared launch, while overheat weakens it. These intents are part of
InputFrame v3/Replay v4. See [BURNOUT_LAUNCH.md](BURNOUT_LAUNCH.md).

## Reset and practice layout

The current local reset returns to the asphalt start and zeros transient physics,
Flow, boost and input state. A future section-aware reset is host-owned online.
The 160×180 m lab now provides asphalt/gravel halves, material patches, a ramp,
bumps, outer boundaries, a start/guide line, marked drift ring, and a gravel-side
hill loop with an accessible climb, elevated hairpin and turning descent. The longer-term target
includes a straight, skid/drift area, linked corners, jump/landing,
bumps/potholes, surface lanes, a continuous drift arena, and an open hairpin route.
Practice collision surfaces should avoid segmented seams and driving-line posts.

F1 opens a paused, local-only feel laboratory for bounded steering, grip, rear
breakaway, rotation, slide stability, and weight-transfer multipliers. It applies
runtime copies only; canonical JSON and hashes remain unchanged, while active
values are visible on the DATA HUD and recorded in JSONL telemetry.

## Later race design

Standard races, ordered checkpoint graphs, valid alternate routes, laps, finish
order, items, Flow Guard, bots, and Drive Assist remain planned only and cannot
constrain the laboratory implementation until their relevant phase begins.
