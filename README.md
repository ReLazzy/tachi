# Tachi

This repository contains the active Godot project. `../tachi` and `../tachi2`
remain read-only historical references and are not runtime dependencies.

The project currently contains a cache-independent Godot 4.7.1 foundation,
canonical base/part/surface data, and the first playable hybrid-physics laboratory.
The kart uses one continuous axle/slip model with combined rear grip, solid-axle
inside-wheel unloading, derived grip/slide/recovery/airborne states, DMC-style Flow
ranks, clean-exit boost rewards, seven physical surfaces, and deeply validated solo
Input Replay v4 with v1/v2/v3 import. Keyboard, gamepad and replay feed one strict
project-owned sequenced InputFrame v3, including clutch, handbrake and direction
intents. Networking, host pair-collision
integration, advanced suspension response, and full route content remain gated by
[TEST_MATRIX.md](TEST_MATRIX.md).
The current 160×180 m practice space includes a marked drift ring, seven material
surfaces with visible wheelspin/inertial slip differences, an accessible ramp,
climb/hairpin/turning descent and bumps, visible rain/snow/clouds, changing sky and
weather/time lighting, boundaries, headlights, practical lights, tire smoke/marks,
wheel motion, and four presentation-only cameras.

Run the current foundation:

```sh
godot --path .
```

Drive with WASD, arrow keys, or a gamepad. **Space** acts as a single
"drift button" — a short tap fires the weight-transfer impulse for drift entry,
holding it past ~150 ms gradually applies the handbrake. **F** spends earned
boost. The transmission is a single sequence **R ↔ N ↔ 1 ↔ 2 ↔ … ↔ 6**: **Q**
walks toward R and **E** walks toward 6. Tap S while stopped and the car
auto-drops through N into R; tap W in R and it walks back through N into 1.
The transmission defaults to AUTO; press **F4** to toggle into MANUAL when you
want to hold gears yourself. In first gear near rest, hold W+S for a rear-wheel
burnout and release S in the green HUD window for a short prepared launch. Press
F1 to open the local driving-feel panel, Tab to toggle the DATA telemetry
overlay, H to hide/restore all gameplay HUD, R to reset, F2 to cycle weather,
F3 to cycle time of day, and C to cycle cameras. Cross material
patches to compare asphalt, gravel, sand, snow, ice and shallow water. The
style rank and contextual throttle guide are bottom-centered; the throttle target
appears only during physical drift entry/hold and changes with the measured kart
state. F5 starts/stops a three-minute input recording, F6 plays the compatible last
recording, and F7 plays the built-in demo. Replay status is shown on DATA.
Runtime telemetry is written at 10 Hz to
`user://telemetry/physics_latest.jsonl` (visible on DATA); each session is capped
at 4 MiB.

Run its clean-start test:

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

Start with the [current status](docs/STATUS.md), [roadmap](docs/ROADMAP.md),
[project decisions](docs/DECISIONS.md), and [documentation index](docs/README.md).
