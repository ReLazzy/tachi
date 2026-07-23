# Networking

## Current status

Networking is not implemented in the current project. It must be built around the
accepted authority and input contracts.

## Authority model

| Responsibility | Authority |
| --- | --- |
| Ruleset/map/manifest and allowed builds | Host |
| Input sampling | Owning client |
| Input acceptance and sequence/rate checks | Host |
| Kart movement, collisions, reset/teleport, score | Host |
| Local responsiveness | Client prediction, reconciled to host |
| Remote display | Buffered interpolation of host snapshots |
| Future checkpoints/laps/items/results | Host |

Clients never submit authoritative transforms, final stats, collision outcomes,
Flow totals, or race progress.

## Input boundary

The host derives player identity from `get_remote_sender_id()`. Each frame has a
monotonic sequence/client tick and bounded finite controls. Validation checks exact
shape/type, byte/field count, numeric finiteness/range, allowed state transition,
ruleset/protocol agreement, sequence window, and per-peer rate. Duplicate, stale,
future, malformed, and spam inputs are rejected with bounded telemetry.

The implemented payload shape and local progression rules are defined in
[INPUT_FRAME.md](INPUT_FRAME.md). Networking must wrap that project-owned contract
and must not introduce a second control dictionary.

## Snapshot/reconciliation target

Authoritative snapshots include server tick, acknowledged input, transform,
velocity and gameplay state sufficient to restore jump, drift, Flow, boost,
surface, build, and reset state. Small local errors smooth; explicit reset/teleport
and large or invalid errors snap. Remote snapshots use a bounded interpolation
buffer and stale-state warning; long extrapolation is not accepted.

## Session lifecycle

Join requires protocol/game version plus ruleset/map manifest agreement before a
kart spawns. Late join receives one authoritative roster/session snapshot. Ready,
map, build, reset, and start operations validate sender role and current state.
Disconnect removes roster, kart, prediction buffers, and pending requests exactly
once.

## Required tests

Two processes must cover join/leave, late join, mismatch, ready/start, build
accept/reject, reset/teleport, cleanup, loss/staleness, and full-state reconciliation.
Hostile tests cover peer spoofing, oversized dictionaries, wrong types, NaN/Inf,
out-of-range controls, replayed sequences, RPC spam, unauthorized operations, and
hostile names/addresses.
