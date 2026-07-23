# Roadmap

Priorities 1–3 are complete: solo Replay v4 (with v1/v2/v3 import), canonical
InputFrame v3 and the complete drivetrain/brake slice pass focused and clean-scene tests.

| Priority | Deliverable | Exit gate |
| --- | --- | --- |
| 3 — implemented | Complete drivetrain and brakes | Dynamic clutch/stall, `R`/`N`, engine braking, high-gear launch, money-shift response, slope-holding handbrake and burnout launch landed with InputFrame v3/Replay v4 and deterministic tests. |
| 4 — next | Build selection and safe tuning | Invalid selections reject; switching a build uses canonical `ConfigService`, resets transient vehicle state and preserves tested hashes/stat effects. |
| 5 — implemented slice | Terrain and environment physics | Slopes, bumps, ramp-driven airborne/landing, seven base surfaces and weather/time composition are deterministic and telemetry-visible; advanced water/deformation remain deferred. |
| 6 | Complete mountain laboratory route | A replaceable continuous-terrain map with linked hairpins, visible collision boundaries, section metadata and safe reset points passes collision-continuity and reset tests. Authoring workflow: [MOUNTAIN_LEVEL_AUTHORING.md](MOUNTAIN_LEVEL_AUTHORING.md). |
| 7 | Host-authoritative networking | Two processes pass authority, join/leave, loss/stale input, reconciliation, payload and rate-limit tests. |
| 8 | Lobby, roster and map start | Manifest/hash agreement, late join, ready/start, build validation and cleanup pass. |
| 9 | Bot-driver slice | A route-following state machine produces only canonical input frames; it cannot write transforms or handling states. Full bots run through host simulation. |
| 10 | Tooling and presentation | Replay comparison/browser, settings persistence, localization, audio cues and measured effect/HUD budgets pass. |
| 11 | Acceptance | Eight-player profile and a 15-minute two-machine soak pass. |

Race progress, items, progression, content distribution and public online services
remain outside the current laboratory/LAN milestone.
