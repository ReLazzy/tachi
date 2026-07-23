# Configuration

## Current status

The first canonical slice is implemented: base, part, surface, ruleset, map, and
replay and environment validators; deterministic config/build/environment hashes; canonical build
derivation; initial base/part/surface data; and validated planar physics plus Flow,
rank, over-throttle, boost and complete sequential-drivetrain parameters. Replay v4 has
bounded file, metadata, start, frame, segment, compatibility and aggregate
validation plus v1/v2/v3 import. Networking and runtime map registry remain later slices.

Environment data owns bounded weather and time profiles. Surface data owns the
material response to wetness, snow, freezing and shallow-water drag. Replay
metadata records the environment hash plus selected weather/time IDs.

## Canonical requirements

Every document has an integer `format_version`, stable ASCII identifier, explicit
schema kind, human-readable metadata where relevant, and bounded values. Directory
load order cannot change canonical hashes. Unknown keys are rejected or preserved
only by an explicit versioned extension policy.

The target ruleset contains:

- allowed vehicle bases and parts using `wheels` and `power_unit` slot names;
- `stat_limits` with named `min`/`max` bounds;
- validated planar RWD drift, Flow/boost, drivetrain and surface parameters;
  collision/network map-session parameters remain schema work;
- player/payload/rate limits needed at trust boundaries;
- a canonical SHA-256 hash over recursively sorted compact JSON.

Builds contain selected IDs, not client-supplied final stats. The host resolves
definitions, clamps or rejects according to the schema policy, calculates the
build hash, and distributes the authoritative result.

## Validation gates

- Reject wrong JSON types, unsupported versions, missing/duplicate IDs and slots,
  unknown allowed references, invalid paths, non-finite values, reversed ranges,
  oversized strings/arrays/dictionaries, and hash mismatches.
- Do not silently clamp hostile network payloads into valid actions; reject and
  record boundary failures. Designer-authored data upgrades may clamp only through
  an explicit versioned upgrade rule with focused tests.
- Prove every effective stat is consumed by runtime behavior.
- Test canonical hashes against reordered dictionaries and repeated directory loads.
- Maintain fixtures for both projects and for rejected malformed documents.

## Conflict policy

Flow and RWD values form one behavioral ruleset and change together behind tests.
Current base, part, surface and physics values remain provisional as recorded in
[DECISIONS.md](DECISIONS.md).
