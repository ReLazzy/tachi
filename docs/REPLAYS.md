# Input Replay

## Current implementation

Replay v4 is an input-only format with a three-minute/60 Hz limit, start origin/yaw,
last-recording workflow, Replay v1/v2/v3 import, and readable legacy run-length demo. The
current implementation performs deep validation before allocation or playback.

The project provides solo-only F5 record, F6 last playback, and F7 demo
playback through the ordinary local controller. Replay output is development data
under `user://replays`; it never supplies transforms, Flow results, or competitive
proof.

### Semantic mapping

Imported Version 1 remains `[throttle, steer, drift, jump]` to preserve its source meaning.
Signed negative throttle becomes service-brake intent; `drift` maps to the current
kart's short weight-transfer input, not a handbrake or direct drift mode. `jump` is
decoded and preserved as a reserved intent. Missing boost/transmission/reset flags
migrate to false.

Replay v4 compact frames contain separate throttle and brake, steer, weight
transfer, reserved jump, boost, shift up/down, transmission toggle, reset, clutch,
handbrake and reverse-select values. Replay v1/v2/v3 signed-pedal frames migrate
into this shape; only v4 can preserve simultaneous pedals required by burnout. On
playback every compact value is decoded into a fresh
project-owned canonical `InputFrame v3` with
separate throttle/brake and a new local sequence/client tick.
The replay array is a storage format only; it is never passed directly to physics.

## Target contract

Replay is a solo laboratory regression tool that stores input frames rather than
transforms. Metadata includes replay format, physics rate, ruleset ID/hash, build
hash, and start origin/yaw. Playback restores the start state and sends frames
through the same controller path as live local input.

Compact frames contain throttle/brake intent, steer, drift, and jump in a fixed
versioned order. Built-in demonstrations may use bounded run-length segments that
expand only after aggregate frame-count checks.

## Trust boundary

Before expansion/playback, reject wrong versions/types, excessive file/array/
segment sizes, non-finite/out-of-range values, invalid booleans/encodings, invalid
start transforms, physics-rate mismatch, and ruleset/build mismatch. Never treat a
replay as competitive proof or accept it as an online transform/result claim.

Files are byte-limited before JSON parsing. Replay v1 frames have exactly four
values, v2 frames nine, v3 frames twelve and v4 frames thirteen; flags must be mathematically integral `0` or `1` (JSON parsers
may represent them as numeric Variants). Metadata strings and start
coordinates are bounded. Demo ticks are summed and validated before any expanded
frame array is built.

Online replay remains prohibited until the host schedules the start tick/transform,
validates compatibility, supplies authority, and tests collision/timing behavior.

## Verification

Focused tests cover v4 dual-pedal/clutch/handbrake/direction/shift/boost round-trip, v1/v2/v3 migration, frame order, normal controller mapping,
wrong hash/build/rate rejection, hostile frame/start/metadata values, aggregate
demo bounds, deterministic 253-frame expansion, and a measured pass through the
kart simulation. Scene smoke also checks HUD status and controller wiring.
