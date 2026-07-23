# Burnout and Prepared Launch

## Player contract

On level ground, select first gear and hold throttle plus the service brake. The
front brake holds the kart while rear drive exceeds rear tire grip. The rear wheels
spin, tire sound/smoke rise and the authoritative burnout heat value fills.

The handbrake is not part of this gesture: it acts on the driven rear axle and
therefore cannot create the intended front-held burnout.

Release the service brake while keeping throttle:

- before the optimal band: ordinary launch, no reward;
- inside the band: a short traction-limited prepared-launch impulse;
- after the band: no free reward;
- at/after overheat: temporarily reduced launch drive.

The reward is deliberately short and bounded. Burnout cannot increase permanent
engine power, Flow score or the stored drift boost meter. It trades preparation
time and an audible/visible warning for a launch timing opportunity.

## Authoritative model

Burnout is derived only when the kart is grounded, in first gear, close to rest,
with sufficient throttle and service brake, no handbrake and a usable clutch. The
input frame continues to carry independent analog pedal values; `burnout_active`,
heat, readiness, overheat, launch timer and launch strength are simulation results.

Keyboard `W+S` reaches the same state with digital pedals. Gamepad triggers retain
the continuous range and can enter/leave the thresholds progressively. Replay v4
stores both axes; Replay v1/v2/v3 remain import-only signed-pedal formats.

## Presentation

- Only rear wheels receive stationary wheelspin animation.
- Existing rear tire particles emit at standstill and scale with burnout heat.
- Existing procedural tire noise consumes physical drive slip.
- DRIVE HUD reports preparation percentage, green release window, perfect launch
  and overheat penalty.
- DATA telemetry exposes every authoritative burnout value.

## Acceptance

- Simultaneous throttle/brake survives InputFrame validation and replay.
- The chassis remains close to stationary while physical drive slip increases.
- Releasing in the configured window beats a cold launch only for the bounded
  launch duration.
- A late/overheated release produces a temporary penalty.
- Neutral, reverse, high gear, airborne state and rear handbrake cannot arm it.
