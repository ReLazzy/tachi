# Project Documentation

These documents describe the current repository. Status and planned behavior are
kept separate.

| Document | Purpose |
| --- | --- |
| [STATUS.md](STATUS.md) | Implemented, partial, deferred, and not-started areas |
| [ROADMAP.md](ROADMAP.md) | Prioritized remaining work and exit gates |
| [DECISIONS.md](DECISIONS.md) | Architectural and gameplay constraints still in force |
| [PRODUCT.md](PRODUCT.md) | Product vision, laboratory milestone, and non-goals |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Module boundaries, contracts, and dependency rules |
| [CONFIGURATION.md](CONFIGURATION.md) | Canonical schemas, hashes and validation requirements |
| [GAMEPLAY.md](GAMEPLAY.md) | Driving target and verified gameplay behavior |
| [PHYSICS_IMPROVEMENTS.md](PHYSICS_IMPROVEMENTS.md) | Hybrid simcade kart model, handling states, assists, and mastery path |
| [TERRAIN_ENVIRONMENT.md](TERRAIN_ENVIRONMENT.md) | Slopes, jumps, surfaces, weather and time-of-day behavior |
| [MOUNTAIN_LEVEL_AUTHORING.md](MOUNTAIN_LEVEL_AUTHORING.md) | Godot/Terrain3D workflow and acceptance gate for the continuous mountain route |
| [DRIVETRAIN_AUDIO_COLLISIONS.md](DRIVETRAIN_AUDIO_COLLISIONS.md) | Sequential gears, procedural audio and host-owned kart impacts |
| [TRANSMISSION_BRAKES_MODEL.md](TRANSMISSION_BRAKES_MODEL.md) | Verified clutch, reverse, money-shift, hill and handbrake target model |
| [BURNOUT_LAUNCH.md](BURNOUT_LAUNCH.md) | First-gear front-brake burnout, timing window, launch reward and overheat contract |
| [NETWORKING.md](NETWORKING.md) | Host-authoritative trust boundary and required protocol gates |
| [TESTING.md](TESTING.md) | Current verification plus future LAN/security/profile gates |
| [REPLAYS.md](REPLAYS.md) | Input-only replay boundary and validation requirements |
| [INPUT_FRAME.md](INPUT_FRAME.md) | One strict sequenced frame for device, replay, simulation, and future host input |
| [PRESENTATION.md](PRESENTATION.md) | Art, assets, palette, UI text, audio, and replaceable visuals |
| [CUSTOMIZATION.md](CUSTOMIZATION.md) | Deferred skins/content-package design and moderation constraints |
| [TUNING.md](TUNING.md) | Build slots, stat meanings, conflict policy, and balance gates |
Repository-level verification lives in [TEST_MATRIX.md](../TEST_MATRIX.md), with
confirmed limitations in [KNOWN_ISSUES.md](../KNOWN_ISSUES.md).
