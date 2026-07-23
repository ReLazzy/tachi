# Drivetrain, Audio and Vehicle Collisions

## Product boundary

The baseline remains easy to start: it boots in automatic sequential mode. A
player can press `G` to cycle assisted/raw manual modes, then use `Z`/`X` to shift,
`Q` for clutch, `B` for handbrake and `V` for reverse. Manual timing exposes the
same authoritative drivetrain without making gear knowledge mandatory for a first
lap. A reset returns to automatic first gear. Full behavior is specified in
[TRANSMISSION_BRAKES_MODEL.md](TRANSMISSION_BRAKES_MODEL.md).

## Deterministic drivetrain

The authoritative physics state owns current gear, engine RPM, automatic/manual
mode, shift cooldown and torque-cut time. Gear ratios, final drive, idle/redline,
torque peak/band and shift thresholds live in the validated ruleset. RPM is
derived from wheel speed, ratio and dynamic clutch coupling. Launch slip, heat,
stall, engine braking and wheel-driven overspeed are authoritative. A shift has a
short torque cut; it never teleports speed.

InputFrame v3 includes shift/mode, clutch, handbrake and reverse-selection intents.
Simultaneous up/down is invalid for imported/network input. Replay v4 records the
full dual-pedal frame; Replay v1/v2/v3 migrate with newer values neutralized, while live older
InputFrames remain rejected.

## Test audio

The local kart creates procedural placeholder audio with no external asset
dependency:

- engine oscillator driven by authoritative RPM/throttle;
- tire layer driven by rear slip, drive slip and saturation;
- short shift transient when the gear changes;
- short impact transient from collision telemetry.

Audio is presentation-only. It cannot change gear, torque, collision response or
Flow, and remote karts will eventually read host snapshot values.

## Kart-to-kart collision contract

The host resolves unordered kart pairs once per fixed tick in stable entity-ID
order. The first slice uses a planar contact normal, relative velocity, inverse
mass, restitution, tangential friction, contact offsets and yaw inertia:

1. Ignore separating pairs.
2. Apply a bounded normal impulse that cannot add kinetic energy.
3. Apply a Coulomb-limited tangential impulse.
4. Apply equal/opposite linear impulses and contact-offset yaw impulses.
5. Apply bounded positional correction for penetration.
6. Derive impact severity/recovery from closing speed; never accept it from a
   client.

Low-speed rubbing mostly separates the bodies. A rear-end hit transfers speed.
A glancing hit adds rotation. A high-speed head-on impact removes energy, pushes
both karts apart and exposes a longer recovery window. Damage, detachable parts,
driver injury and client-authored impulses are outside the kart-racing scope.

Static walls continue through Godot collision geometry. The controller measures
the post-slide velocity delta for impact telemetry/audio; competitive kart-pair
outcomes use the pure host solver, not `CharacterBody3D` ordering.

## Acceptance

- Automatic mode completes an acceleration run without shift input.
- Manual up/down/toggle intents survive InputFrame/Replay round trips.
- Wrong/early shifts reduce torque through RPM/torque cut without producing NaN.
- Procedural players exist and track RPM/slip/impact without simulation writes.
- Pair impulses conserve linear momentum within tolerance and never increase
  closing energy; separating contacts are unchanged.
- Equal inputs and contacts produce identical drivetrain/collision results at 60 Hz.
