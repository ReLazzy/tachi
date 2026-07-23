# Project Status

This file describes code that exists in the current project. Planned behavior is
kept in [ROADMAP.md](ROADMAP.md).

| Area | Status | Current boundary |
| --- | --- | --- |
| Foundation | Implemented | Godot 4.7.1 project starts from a clean copy without `.godot` cache. |
| Configuration and builds | Partial | Canonical base/part/surface/ruleset data, validation, hashes and build derivation work; build-selection UI and runtime hot swap are next. |
| Vehicle simulation | Partial | Tested RWD/axle/slip model; sequence-based `R↔N↔1..6` shifting (Q/E) with auto-reverse on brake-at-rest, binary AUTO↔MANUAL toggle (raw clutch mode retired), dynamic assisted clutch, engine braking, money-shift response, slope handbrake and timed burnout/prepared launch; traction-limited surfaces, slopes/air/landing, longitudinal load transfer (trail-brake rotates, throttle plants rear), reverse yaw boost for responsive backing steer, one-shot air-flip charge, keyboard-smoothed pedals, Flow and boost. Advanced suspension and host integration of pair collisions remain. |
| Input and local control | Implemented offline | InputFrame v3 routes keyboard, gamepad and Replay v4—including dual pedals, clutch, handbrake, direction and shift intents—through controller, physics, Flow and guidance. Online acceptance is not implemented. |
| Laboratory | Partial | Playable 160×180 m practice space with traversable material zones, accessible ramp, climb/hairpin/turning descent, bumps, variable sky/weather particles, boundaries, drift ring, marks, smoke, lights and four cameras; remaining linked route sections and reset points remain. |
| Presentation and HUD | Partial | Compact DRIVE/DATA HUD, complete drivetrain diagnostics/warnings, contextual guidance, procedural engine/tire/shift/money-shift/impact test audio, hide toggle and feel lab work; final audio/art/localization remain. |
| Replay and telemetry | Implemented offline | Bounded solo Replay v4 with v1/v2/v3 import and bounded JSONL telemetry pass focused tests; replay browser, comparison and retention controls remain. |
| Networking and lobby | Not started | Host authority, manifests, reconciliation, roster and ready/map flow require two-process tests. |
| Bots and race systems | Deferred | Input contract is ready for bot drivers, but route/navigation and host simulation are prerequisites. |
| Acceptance | Not started | Eight-player profiling and a 15-minute two-machine soak remain final gates. |

The live verification record is [TEST_MATRIX.md](../TEST_MATRIX.md); confirmed
limitations are [KNOWN_ISSUES.md](../KNOWN_ISSUES.md).
