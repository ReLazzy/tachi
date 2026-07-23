# Product and Scope

## Vision

Tachi is an extensible, social arcade kart racer for short sessions with friends.
The long-term identity combines readable arcade handling, modular vehicle builds,
private self-hosted play, data-driven content, and a pixel-art/low-poly mixed-media
presentation. Godot scenes remain the authoring layer; gameplay rules and content
selection use validated versioned data.

## Current milestone

The repository implements a playable offline vehicle/drift laboratory. The next
product milestone is a reliable LAN-first laboratory, not a complete race. It must
eventually let 1–8 players compare light, balanced, and heavy bases with a small
wheels/power-unit matrix on repeatable practice sections.

The laboratory target includes acceleration/braking, RWD-style controlled drift,
Flow/boost, jump, surfaces, safe reset, host-approved builds, client prediction,
remote interpolation, diagnostics, and solo input replay. Current implementation
truth lives in [STATUS.md](STATUS.md).

## Product principles

1. Correct shared outcomes and reliable recovery outrank visual polish.
2. Arcade handling must be readable and consistent, not physically exhaustive.
3. Tuning offers understandable trade-offs without a mandatory best build.
4. Host-selected rules and content are versioned, validated, and hashed.
5. Presentation is replaceable and cannot change hitboxes or gameplay values.
6. New abstractions are added only for a proven second use.

## Deferred scope

Ordered checkpoints, laps, countdown, results/rematch, items, bots, progression,
skins, content distribution, public matchmaking, relays/room codes, dedicated
server exports, and platform integration are deferred. Roadmap and customization
documents describe boundaries, not implementation promises.
