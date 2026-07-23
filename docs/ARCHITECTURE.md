# Architecture

## Current architecture

The cache-independent composition root now authors the physics pad, local kart,
and diagnostic HUD. `hybrid_kart_physics.gd` is pure fixed-step math;
`local_kart_controller.gd` adapts input, world velocity, collision surfaces, and
reset; `physics_hud.gd` only reads emitted diagnostics. All dependencies use
explicit resources and avoid the editor-generated global script-class cache.

## Target module boundaries

| Module | Owns | Must not own |
| --- | --- | --- |
| Configuration | JSON loading, version upgrades/validation, canonical hashes | Physics stepping, UI nodes, transport |
| Vehicle build | Selected IDs and derived stats | Lobby widgets, movement, network transport |
| Input frame | Bounded per-tick controls and sequence | Vehicle state or authoritative outcomes |
| Drift/RWD math | Pure axle, slip, quality, boost calculations | Scene lookup, UI, RPC |
| Kart simulation | Movement, surfaces, jump, drift/Flow, collision response | Lobby selection, race progress, presentation |
| Kart presentation | Model, wheels, smoke, lights, audio feedback | Authoritative gameplay writes |
| Map composition | Geometry, surface IDs, spawn/reset metadata | Player roster, build validation |
| Session protocol | Connection lifecycle, manifests, authenticated RPC routing | Driving formulas or UI layout |
| Replication | Input submission, snapshots, interpolation, reconciliation | Ruleset/content eligibility |
| Lobby/UI | User intent and state display | Trust decisions or direct simulation mutation |
| Replay | Validated solo input recording/playback | Claimed transforms, online authority |
| Telemetry | Bounded diagnostic events and output policy | Gameplay decisions |

## Shared target contracts

```text
SelectedBuild: base_id, parts{wheels,power_unit}, ruleset_id/version/hash, build_hash
InputFrame: format_version, sequence, client_tick, throttle, brake, steer,
            weight_transfer, boost, jump, reset_request
KartSnapshot: server_tick, acknowledged_input, transform, linear/angular state,
              ground/jump/drift/Flow/boost/surface/build state
SessionManifest: protocol/game versions, ruleset/map IDs+versions+hashes,
                 roster and selected build hashes, required content
```

Contracts are JSON-compatible at service boundaries, but high-frequency wire
encoding may use compact typed arrays after validation tests exist.

The implemented field contract and routing are specified in
[INPUT_FRAME.md](INPUT_FRAME.md).

## Dependency rules

- Shared foundations do not depend on a specific lab, track, mode, or vehicle.
- Simulation never writes HUD widgets or reads lobby selections directly.
- Presentation reads diagnostics/events but cannot mutate authoritative state.
- UI requests actions through services; it does not call remote kart internals.
- The host derives identity from the RPC sender and never trusts a payload peer ID.
- Stable composition belongs in scenes where practical; procedural placeholders
  remain behind map/presentation interfaces.
- Test-only hot swap, replay controls, and telemetry are composed out of races.
