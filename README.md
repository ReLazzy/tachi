# Tachi

Tachi is a LAN-first arcade kart racer built on Godot 4.7.1. It aims for
readable, "fun karting with drift" handling over simulation fidelity: short
sessions with friends, self-hosted play, modular vehicle builds, and a
pixel-art / low-poly mixed-media look. Scenes are the authoring layer;
gameplay rules and content live in versioned, hashed data.

## What's playable today

A local vehicle and drift laboratory. One deterministic 60 Hz pure planar
kart model powers the controller, tests and replay:

- RWD axle/slip model with combined rear grip, solid-axle inside-wheel
  unloading and derived GRIP / ROTATION / CONTROLLED_SLIDE / OVERROTATION /
  AIRBORNE states.
- Full `R ↔ N ↔ 1..6` sequential gearbox, dynamic assisted clutch, engine
  braking, redline / money-shift, longitudinal weight transfer, air control
  with a one-shot flip charge and keyboard input smoothing.
- Seven physical surfaces (asphalt, gravel, mud, sand, packed snow, ice,
  shallow water) with visible wheelspin and inertial slip differences,
  weather and time-of-day lighting.
- DMC-style Flow with D–SSS ranks, quality, combo and clean-exit boost.
- Bounded solo Input Replay v4 with v1/v2/v3 import; runtime JSONL
  telemetry at 10 Hz, capped per session.
- A 160×180 m practice space with a marked drift ring, material patches,
  accessible ramp, climb / hairpin / turning descent, bumps, boundaries,
  headlights and four cameras.

Networking, host-owned pair collisions, race content and lobby flow are
gated by [TEST_MATRIX.md](TEST_MATRIX.md). Live area status:
[docs/STATUS.md](docs/STATUS.md).

## Run

```sh
godot --path .
```

### Controls

- **W / A / S / D** — throttle, steer, service brake.
- **Space** — drift button. Short tap fires the weight-transfer impulse
  for drift entry; hold past ~150 ms to gradually apply the handbrake.
- **Q / E** — walk the sequential gearbox toward `R` / toward `6`. Auto
  mode still upshifts on its own; manual holds gears.
- **F** — spend earned boost.
- **F4** — toggle AUTO ↔ MANUAL transmission.
- **R** — reset. **Tab** — DATA telemetry overlay. **H** — hide HUD.
  **F1** — feel-tuning panel. **F2 / F3** — weather / time of day.
  **C** — cycle cameras.
- **F5 / F6 / F7** — start-stop a three-minute input recording, play the
  last compatible recording, play the built-in demo.

Auto-reverse: at rest in a forward gear, hold the brake ~0.25 s and the
kart walks itself through N into R; mirror behaviour on throttle in R.
In first gear near rest, hold W+S for a burnout and release S inside the
green HUD window for a prepared launch.

## Tests

```sh
godot --headless --rendering-method gl_compatibility --path . --script tests/test_boot.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_config.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_input_frame.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_input_smoothing.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_environment.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_physics.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_weight_transfer.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_flow.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_guidance.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_feel_tuning.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_replay.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_collision.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_local_kart.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_telemetry.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_hud.gd
```

## Documentation

Start with the [current status](docs/STATUS.md), [roadmap](docs/ROADMAP.md),
[product vision](docs/PRODUCT.md), [architecture](docs/ARCHITECTURE.md),
[gameplay](docs/GAMEPLAY.md) and the full [documentation index](docs/README.md).
Repository-level verification is in [TEST_MATRIX.md](TEST_MATRIX.md); known
limitations in [KNOWN_ISSUES.md](KNOWN_ISSUES.md).
