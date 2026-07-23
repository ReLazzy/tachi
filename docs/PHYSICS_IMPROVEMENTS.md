# Hybrid Kart Physics Direction

## Implementation status

The first planar slice is implemented in `hybrid_kart_physics.gd` and connected to
the local laboratory. Engine falloff/drag, speed-sensitive steering, axle slip,
combined rear grip, inside-rear unloading, drift weight-transfer assist, surface
speed/grip, finite recovery, and the five grounded handling states have automated
checks. A separate pure Flow layer now evaluates physical controlled slides,
countersteer, throttle balance and over-throttle exposure; it produces D–SSS ranks,
score/combo, and clean-exit boost charge without creating the drift. The
coefficients remain provisional. Slope gravity and bounded airborne/landing states
are implemented. **Longitudinal weight transfer** now derives `front_load`/`rear_load`
from `longitudinal_accel` and scales tire forces through `sqrt(load)`; braking
lifts the rear and helps rotation (trail-braking), throttle plants the rear and
reduces front bite. The effect is arcade-bounded (±0.35 shift) and disabled while
airborne. **Landings preserve horizontal momentum**: the old multiplicative
`landing_speed_loss_per_mps` cut is removed; only the pre-existing traction dip
(`landing_grip_multiplier` × `landing_recovery`) and a new normalized
`chassis_squat` (visual layer) remain. **Air control** is now active: while
airborne, `steer` nudges `yaw_rate` by `air_yaw_authority`, and pressing `jump`
spends a one-shot `air_flip_charge` for a bounded `air_flip_impulse` in the
steered direction. The charge refills on ground contact. Visual roll/pitch on
`LeanPivot` derive from `yaw_rate * speed` and `longitudinal_acceleration` /
`chassis_squat` and never influence the pure model. Advanced collision response,
deformable terrain and full acceptance playtests remain future gates.

## Product goal

The physics should be easy to control in the first minute and continue revealing
depth after many hours. A full racing simulator would work against that goal; a
pure scripted drift mode would make mastery shallow. The recommended direction is
**simcade kart physics**: real causes of rotation and loss of grip, simplified into
a stable, host-authoritative fixed-step model with carefully limited assists.

The player should initially understand only “accelerate, steer, brake, drift.”
Later they can learn racing line, weight transfer, lift-off rotation, trail braking,
throttle balance, countersteer, surface grip, build trade-offs, and drift exit.

## Core model

Front/rear slip and rear saturation are combined with the defining behavior of a
real kart: the solid rear axle resists a tight turn until the inside rear wheel is
unloaded. Flow and HUD presentation observe this model; they never replace tire
forces or create a separate drift physics mode.

The resulting model has four continuous layers:

1. **Planar chassis:** longitudinal/lateral velocity, yaw, and yaw rate at a fixed
   60 Hz host tick.
2. **Axles and tires:** front/rear slip angles, lateral forces, and a combined grip
   budget shared between acceleration/braking and cornering.
3. **Kart-specific load behavior:** steering, lateral acceleration, braking, and
   chassis-flex approximation unload the inside rear wheel; rear drive torque uses
   the remaining rear grip budget.
4. **Vertical/recovery layer:** ground contact, jump, gravity, landing impact, and
   safe reset remain separate from planar tire calculations.

This keeps the important physical causes without requiring tire temperature,
pressure, suspension geometry, or a general-purpose simulator.

## Do not make “drift” a force mode

Grip and drift should use the same force equations. A drift is an observed region
of continuous state, not a switch that swaps the kart to unrelated handling.

The drift control remains for accessibility, but its implemented physical meaning is
a short **rotation/weight-transfer impulse**: temporarily increase inside-rear
unloading and allow rear breakaway during committed steering. It must not lock an
angle, supply free lateral velocity, or guarantee a drift.

The first ruleset uses a 0.32-second pulse with explicit attack/release. Holding
the key decays to zero; releasing re-arms the next tap. It is not a handbrake and
does not directly brake or lock either rear wheel.

Advanced players should eventually be able to create the same rotation without
the assist through lift-off, braking during turn-in, and throttle timing. This gives
one control scheme two skill layers instead of separating beginners and experts
into different physics.

## Derived handling states

States are derived after forces are calculated. They drive HUD, sound, particles,
Flow scoring, safety assists, telemetry, and network snapshots; they should not
replace the continuous force model. Thresholds below are concepts, not final tuning.

| State | Observable condition | Player meaning |
| --- | --- | --- |
| `GRIP` | Low body/rear slip, stable yaw | Ordinary steering and racing line |
| `ROTATION` | Rear load falling or slip rising during turn-in | Kart is beginning to rotate |
| `CONTROLLED_SLIDE` | Useful body angle, rear slip, stable yaw, valid countersteer | Deliberate drift that may earn Flow |
| `OVERROTATION` | Angle/yaw divergence exceeds recoverable band | Lift/countersteer/recover immediately |
| `SPIN_RECOVERY` | Persistent excessive rotation or invalid orientation | Flow ends; bounded recovery assistance applies |
| `AIRBORNE` | No valid ground contact | Tire forces disabled; limited air control |
| `LANDING_RECOVERY` | Recent impact/contact reacquisition | Short stability blend prevents physics spikes |

Use entry/exit hysteresis and minimum dwell times so telemetry and effects do not
flicker around thresholds. Snapshot both the continuous values and the derived
state; never trust a client-submitted state label.

## Tire and axle behavior

### Slip forces

Calculate velocity at each axle from chassis velocity and yaw rate. Steering angle
changes the front wheel direction, producing front and rear slip angles. Each axle
uses a smooth saturating lateral-force curve: approximately linear near zero slip,
peaking at useful slip, then falling gently rather than snapping to zero.

### Combined grip

Acceleration, braking, and lateral force share one axle grip budget. High rear
drive torque therefore leaves less rear lateral capacity and can create power
oversteer. Braking shifts the balance forward and can initiate rotation. A simple
friction ellipse is enough; a full tire model is unnecessary.

### Solid rear axle and inside-wheel unloading

A real kart has no rear differential. Both rear wheels want the same rotational
speed, so a tight corner requires the inside rear tire to unload or scrub. Approximate
this with an `inside_rear_load` value derived from steering, lateral acceleration,
speed, braking/lift transient, chassis-flex tuning, and the optional drift assist.

- High inside-rear load produces understeer/scrub.
- Correct unloading lets the kart rotate cleanly.
- Excessive unloading plus throttle saturates the rear and begins a slide.
- Restoring load and reducing slip lets the rear recover progressively.

This creates a kart-specific mastery path instead of making the vehicle feel like a
small rear-wheel-drive car.

### Speed and acceleration

Avoid a hard top-speed clamp as the primary behavior. Use engine force that fades
with speed plus aerodynamic/rolling drag, then keep a generous safety cap only for
invalid-state protection. Uphill, downhill, surfaces, build weight, and boost will
then interact naturally while remaining tunable.

### Transmission scope

The baseline kart uses a six-speed sequential drivetrain. Automatic shifting is
the default, preserving first-minute readability; `G` enables manual mode and
`Z`/`X` select adjacent gears. Wheel speed, ratios and final drive derive engine
RPM; a bounded torque curve, redline cut, cooldown and shift torque interruption
make timing physically meaningful. The completed slice adds neutral, explicit
reverse, clutch coupling/stall, ratio-dependent engine braking, assisted over-rev
rejection, raw money-shift response and a separate slope-holding handbrake. See
[TRANSMISSION_BRAKES_MODEL.md](TRANSMISSION_BRAKES_MODEL.md).

Gear/drivetrain state is authoritative and all controls belong to InputFrame v3.
Replay v4 stores them; legacy Replay v1/v2/v3 import with neutral/signed older values. Mastery
still depends on line, braking, weight transfer, surfaces and
throttle balance—the manual box may preserve torque but cannot add free power.

## Accessibility assists

Assists should reduce sudden failure without choosing the racing line or performing
the drift. Their strengths belong in the ruleset and should be visible in telemetry.

- Speed-dependent steering range prevents twitchy high-speed input.
- Keyboard/gamepad input curves provide progressive throttle and steering.
- Low-speed yaw assistance helps the kart turn without artificial lateral jumps.
- Drift-control rotation assist makes initiation readable but decays quickly.
- Near the recoverable limit, bounded yaw damping gives the player time to react;
  it does not apply automatic optimal countersteer.
- Landing recovery stabilizes only the short contact transition.
- Optional beginner Drive Assist may be stronger, but must be host-configurable and
  must not add speed, Flow, or a better racing line.

The default stable build should tolerate rough inputs. Mastery comes from needing
less assist and preserving more speed, not from unlocking a different ruleset.

## Flow and scoring

Flow should measure the outcome of driving, never directly create the slide. Use
gates for minimum speed and valid contact, then a smooth quality score from:

- useful body angle rather than maximum angle;
- yaw stability and absence of growing overrotation;
- rear slip/saturation in a controllable band;
- countersteer appropriate to drift direction;
- throttle/brake balance;
- speed retention and surface modifier.

A geometric mean is preferable to multiplying many raw factors: one invalid factor
still makes quality zero, while one imperfect input does not collapse all feedback.
The throttle band must remain wide enough for keyboard input; the virtual-pedal
curve teaches modulation without requiring analog hardware.

The `drift` build stat should change breakaway/recovery characteristics, not multiply
Flow points directly. Otherwise a build can earn more score for identical player
execution and turns tuning into an invisible scoring advantage.

Grip racing must remain viable. Drifting should be advantageous in suitable turns
or for building a later boost, but a drift on every corner should lose time through
scrub, angle, and longer distance.

The first implementation uses D, C, B, A, S, SS, and SSS ranks over a decaying
style meter. Quality uses a geometric mean of speed, body angle, rear saturation,
yaw stability, throttle balance, and countersteer. Sustained over-throttle reduces
quality after a warning threshold and eventually creates physical overrotation.
A controlled chain of at least 0.4 seconds awards boost only when it exits cleanly
into grip/rotation; overrotation or spin ends the chain without a reward. Earned
charge is player-activated with `E` and cannot exceed the ruleset capacity.

## Public stats and internal parameters

Keep the six readable public stats, but derive internal physical parameters from
them through one tested build service.

| Public stat | Internal effects to test |
| --- | --- |
| Weight | Mass proxy, yaw inertia, load-transfer response, contact resistance |
| Acceleration | Low/mid-speed engine force and recovery |
| Top speed | High-speed engine falloff and drag balance |
| Grip | Tire-force peak and surface sensitivity |
| Handling | Steering ratio/rate and inside-rear unloading response |
| Drift | Rear breakaway progression and recovery window |

Do not let one public stat secretly control many unrelated bonuses. Each mapping
needs monotonic tests and telemetry that explains the result.

## Other improvements

### Learning feedback

- Tire sound should begin before visual smoke and intensify with slip.
- Camera/body motion should show load transfer without changing simulation.
- HUD advice should state one actionable correction: brake earlier, reduce steer,
  add throttle, lift, or countersteer.
- Flow color/sound should communicate stable quality, not merely meter amount.

### Practice tools

- Repeatable skid-pad, constant-radius ring, braking/turn-in lane, slalom, and
  surface-transition tests.
- Input-only replay with a result summary: peak angle, speed loss, stable-drift
  duration, overrotation count, and exit speed.
- Optional local ghost only after replay validation; it remains non-authoritative.
- Build A/B comparison that changes one part at a time and records the delta.

### Telemetry

Record front/rear slip, forces, rear load/unloading, tire grip use, yaw target/error,
assist contributions, surface, public/internal build parameters, and state changes.
Telemetry must distinguish player input, physical response, and assist output.

## Implementation sequence

1. Port and test pure axle/slip calculations without scene or networking code.
2. Add combined grip and engine-force/drag curves.
3. Add the solid-axle inside-rear unloading approximation.
4. Implement derived states with hysteresis; use them only for diagnostics first.
5. Add limited assists one at a time with before/after replay tests.
6. Connect Flow/boost to validated physical quality. **Implemented for the first local slice.**
7. Add vertical contact, jump, landing recovery, and surface modifiers.
8. Integrate a local kart, then host simulation and full-state snapshots.

At every step, compare the same input replay across light/balanced/heavy and
Grip/Drift builds. Do not tune more than one physical mechanism at once.

## Acceptance criteria

- A new player can complete the lab loop without learning drift.
- Full steering/full throttle does not cause constant unexplained spins.
- A practiced player is faster through line choice, rotation timing, throttle, and
  exit—not because Flow supplies free speed for holding a button.
- Grip and drift builds feel different in measured behavior without one winning
  every section.
- Lift, braking, throttle, countersteer, and surfaces produce explainable changes.
- The same host input stream produces bounded repeatable results at fixed tick rate.
- No state, assist, stat, or HUD value claims behavior that lacks a test.
