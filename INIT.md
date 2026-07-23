# Tachi Development Guide

## Project

This directory is the active Godot 4.7.1 project for a LAN-first arcade kart
racer. The current milestone is a reliable vehicle/drift laboratory, not a full
race. Historical projects `../tachi` and `../tachi2` are read-only references and
must never become runtime dependencies.

Start every development session with:

- [docs/STATUS.md](docs/STATUS.md) for implemented boundaries;
- [docs/ROADMAP.md](docs/ROADMAP.md) for the next verified slice;
- [docs/DECISIONS.md](docs/DECISIONS.md) for constraints still in force;
- [TEST_MATRIX.md](TEST_MATRIX.md) and [KNOWN_ISSUES.md](KNOWN_ISSUES.md) for evidence
  and limitations.

## Priorities

1. Correctness and host-authoritative outcomes.
2. Reliability under malformed data, disconnects and network delay.
3. A complete, readable playable laboratory.
4. Maintainable module boundaries and explicit contracts.
5. Performance proven by measurement at the eight-player target.
6. Presentation polish.

## Non-negotiable contracts

- The future host owns builds, movement, collisions, resets, score and race state.
  Clients submit bounded sequenced inputs and never authoritative transforms.
- Keyboard, gamepad, replay, future bots, prediction and networking use the single
  canonical frame from [docs/INPUT_FRAME.md](docs/INPUT_FRAME.md).
- Simulation, presentation, input, networking, configuration, UI, map composition,
  telemetry and replay stay separable.
- Gameplay values live in validated versioned data. Every public stat needs a test
  proving its runtime effect.
- Stable composition belongs in reusable scenes; physics/scoring math stays pure
  and deterministic where practical.
- Implement one small vertical slice at a time and update status, tests and topic
  documentation in the same change.

## Verification gates

- Run configuration/hash, input, physics, Flow, guidance, replay, local scene and
  telemetry tests from a clean temporary copy without `.godot`.
- Networking requires two-process lifecycle, manifest, authority, stale/loss,
  reconciliation and hostile payload/rate tests.
- Final acceptance requires an eight-player profile and a 15-minute two-machine
  soak without duplicate/stale karts or unrecoverable divergence.

## Scope

Build selection, complete laboratory routing, missing vehicle layers and LAN
authority come next in [docs/ROADMAP.md](docs/ROADMAP.md). Race progress, items,
progression, content distribution and public online services remain deferred.
Bots may be introduced after route/navigation metadata exists, but they must only
produce canonical input and must run through host simulation online.

## Workspace safety

- Work only inside this directory unless the user explicitly requests otherwise.
- Treat `../tachi` and `../tachi2` as read-only. Never run import, upgrade,
  formatting or project-generation commands against them.
- Do not commit `.godot`, `.uid`, telemetry, replay output, logs or build artifacts.
- Keep generated test/cache files in the operating system temporary directory.
- Do not add a framework, addon, dependency or second runtime contract without a
  documented need and focused tests.
