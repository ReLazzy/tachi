# Transmission, Clutch and Brake Model

## Decision and implementation status

The vehicle target is a **simcade six-speed sequential kart**, not a claim of a
complete road-car manual transmission. FIA KZ karts provide the relevant racing
reference: a 125 cc engine and six-speed gearbox. The project deliberately adds
neutral, reverse and a parking/handbrake because the laboratory has slopes,
resets and low-speed recovery where those controls improve playability.

The complete deterministic slice is implemented: `R/N/1–6`, ratio-dependent wheel
leverage, dynamic clutch slip/heat/stall, automatic/assisted/raw modes, engine
braking, direction and over-rev lockouts, raw money-shift shock/stress, and a
separate rear handbrake. Permanent mechanical damage remains disabled by the
baseline ruleset, and normalized heat/stress are simcade signals rather than a
component-level engineering simulation.

## Verified physical behavior

### Wheel speed, gear and engine speed

With an engaged clutch, wheel speed back-drives the engine through the selected
gear and final drive:

```text
coupled_engine_rpm = wheel_rpm * abs(gear_ratio) * final_drive
```

A lower gear produces more engine RPM and wheel torque at the same road speed. A
higher gear produces less RPM, less wheel torque and less engine braking. The
clutch allows temporary slip between actual engine RPM and coupled RPM; it must
not be represented by permanently clamping the engine to idle.

### Launching

First gear is the normal launch gear because its ratio multiplies wheel torque.
Starting in a high gear is not literally impossible, but it requires much more
clutch slip, makes the engine lug, heats the clutch and can stall the engine. The
implemented model therefore behaves as follows:

- first gear plus progressive clutch engagement gives the normal launch;
- second gear can produce a slow, hot launch and may help on very low-grip ground;
- high-gear launches bog or stall unless gravity has already accelerated the kart
  enough to give a viable coupled RPM;
- automatic and assisted-manual modes operate the same simulated clutch for the
  player; assistance does not create extra torque.

### Downhill and engine braking

Gravity may accelerate a kart with the clutch disengaged or the transmission in
neutral. Once road speed is high enough, a higher gear can be engaged without
stalling because the wheels supply compatible engine RPM. That does **not** make
a higher gear the normal choice for controlling a descent: it produces lower RPM
and weaker engine braking. A suitable lower gear holds speed more effectively,
while too low a gear can over-rev the engine or break rear traction.

The simulation couples slope gravity, clutch torque and engine drag. It
must reach different downhill equilibrium speeds in neutral, a high gear and a
low gear; it must not apply a hidden slope speed bonus.

### Downshift and money shift

Before accepting or engaging a downshift, simulation calculates the RPM implied
by current wheel speed and the requested lower ratio. A normal downshift may
briefly disturb the driven axle unless revs are matched. A "money shift" occurs
when a mechanically selected low gear back-drives the engine beyond its safe
speed; an electronic rev limiter cannot prevent wheel-driven over-rev.

The baseline response is deterministic and readable:

1. Up to redline: accept the shift and apply ordinary clutch/rev-match response.
2. Mild overspeed: accept it, spike RPM, add driveline shock/rear slip, interrupt
   Flow and accumulate drivetrain stress.
3. Beyond the mechanical limit: assisted mode rejects the request with HUD/audio
   feedback; unassisted clutch engagement causes severe rear-axle shock, a longer
   torque-loss/recovery window and maximum stress.
4. Permanent engine failure is disabled in the baseline ruleset. A later optional
   damage ruleset may turn accumulated stress into damage, but clients never
   author damage outcomes.

Automatic mode never requests an over-revving gear. Manual mode owns the timing;
optional auto-clutch/rev-match assistance may protect a beginner without changing
the gear ratios or tire forces.

### Neutral and reverse

Authoritative gear state is `R`, `N`, `1..6`. Reverse uses a separate
negative ratio; throttle supplies reverse drive and the service brake always
opposes current motion. Selecting reverse is allowed only near standstill and
must pass a direction lockout. This replaces the current brake-as-reverse shortcut.

Real road manuals include reverse and lock it out while moving. A racing KZ
reference establishes the six forward-speed gearbox but does not require reverse;
the project reverse gear is therefore an explicit simcade recovery feature.

### Service brake, handbrake and weight transfer

The three controls remain distinct:

- **service brake:** progressively brakes the kart in either direction;
- **parking/handbrake:** applies rear-axle braking, holds the kart on a slope at
  rest, and may lock/reduce rear lateral grip when used at speed;
- **weight-transfer assist:** the existing short inside-rear unloading pulse. It
  never locks a wheel and remains a separate mastery/accessibility tool.

At rest, handbrake force counters slope gravity up to a configured holding limit.
At speed it consumes the rear combined-grip budget instead of anchoring or
teleporting the kart. It can help initiate rotation, but excessive use causes lost
speed or overrotation and does not guarantee a valid drift or Flow score.

### Front-brake burnout and launch timing

Simultaneous service brake and throttle are valid independent pedal intents. In
first gear near rest, their configured overlap holds the chassis through front
brake bias while rear drive produces measured wheelspin. Releasing the service
brake in the optimal heat band creates a short bounded prepared-launch impulse;
releasing early gives no reward and overheat temporarily weakens the launch. The
handbrake cannot arm this state because it brakes the driven rear axle. See
[BURNOUT_LAUNCH.md](BURNOUT_LAUNCH.md).

## Modes and easy-start/mastery path

- **Automatic:** selects safe forward gears and operates the simulated clutch.
- **Manual assisted:** player selects gears; auto-clutch/rev-match is visible and
  hazardous downshifts may be rejected.
- **Manual unassisted:** player owns clutch engagement and accepts driveline shock,
  stall and overspeed consequences.

All modes run the same authoritative engine, clutch, gear, axle and tire equations.
Assistance supplies bounded control input only; it cannot add power or grip.

## Authoritative state and input migration

The drivetrain state needs gear direction, dynamic engine RPM/angular velocity,
clutch engagement/slip/temperature, stall state, engine-braking torque,
drivetrain stress, handbrake force and shift-rejection reason. These values belong
to simulation snapshots and telemetry, never client-authored input.

Clutch, handbrake and explicit reverse selection are exact InputFrame v3/Replay v4
fields. Replay v1/v2/v3 migrate with neutral or signed older values; live older InputFrames are
rejected. Input, replay, physics, HUD, audio and tests landed as one vertical slice.

## Automated acceptance

- First gear launches normally; sixth gear bogs/stalls or needs downhill road speed.
- Clutch slip conserves bounded energy and raises clutch temperature under load.
- Neutral rolls on a slope without engine braking.
- At equal road speed, a lower gear yields higher RPM and stronger engine braking.
- A safe downshift stays below redline; hazardous predicted RPM produces the
  configured reject or money-shift response.
- Reverse cannot engage while moving and throttle drives backward only in `R`.
- Service brake opposes both forward and reverse motion.
- Handbrake holds the configured test slope at rest and consumes rear grip at speed.
- First-gear overlapping pedals create stationary rear wheelspin; release timing
  distinguishes ordinary, rewarded and overheated launches.
- Automatic mode never stalls or selects an overspeed gear in the reference run.
- InputFrame v3/Replay v4 migration and host validation remain deterministic at 60 Hz.

## Primary references

- [FIA Karting 2026 presentation: KZ uses a 125 cc engine and six-speed gearbox](https://backend.fiakarting.com/sites/default/files/PRESENTATION_DOSSIER_FIA_KARTING_2026_vEN_v5_0.pdf)
- [Mazda manual-transmission operation: clutch use, reverse lockout, downshift skid risk and parking in 1/R](https://owners-manual.mazda.com/gen/en/mazda3/mazda3_8hc8ee19b/contents/05290103.html)
- [Honda manual-transmission guidance: over-rev/stall indicators, downhill engine braking and reverse lockout](https://techinfo.honda.com/rjanisis/pubs/OM/AH/AT402525IOM/enu/details/131271047-330562.html)
- [Honda hill-start behavior and the distinction between hill assist and parking brake](https://techinfo.honda.com/rjanisis/pubs/om/ah/b3s52424iom/enu/details/131236047-43405.html)
- [Eaton driver instructions: start-gear lugging, grade-aware shifts and engine-overspeed protection](https://www.eaton.com/content/dam/eaton/products/transmissions/vehicle-transmissions/ultrashift-plus-pv/ultrashift-plus-driver-instructions-1110-en-us.pdf)
