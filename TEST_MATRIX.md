# Test Matrix

| Area | Required check | Current result |
| --- | --- | --- |
| Clean checkout | Main project parses/starts without `.godot` cache | **Pass** from fresh temporary copy on Godot 4.7.1 |
| Boot unit | Main scene loads, instantiates, and reaches ready | **Pass:** `BOOT_TESTS_OK` |
| Canonical schemas | Base/part/surface/ruleset/map/replay | **Partial pass:** implemented slice validates; drift/jump/network/map registry remain |
| Canonical hashes | Stable across insertion order and repeated loads | **Pass** for recursive dictionary ordering and current config/build load |
| Compatibility fixtures | Historical base, part, surface, ruleset, map and replay shapes | **Partial pass:** accepted shapes pass; malformed-fixture coverage remains incomplete |
| Canonical input frame | InputFrame v3 exact fields/types, independent pedals and shift conflicts, duplicate/stale/future progression, device/gamepad/replay routing, rejection diagnostics | **Pass:** `INPUT_FRAME_TESTS_OK`; physics/Flow/guidance/Replay v4/local smoke use the same frame |
| Terrain/environment | Seven surfaces, traction-limited sand/snow wheelspin, low-authority inertial water, non-blocking zones, visible weather, slope gravity, airborne/landing recovery, accessible ramp/hill and replay compatibility | **Pass:** `ENVIRONMENT_TESTS_OK`, ordered surface physics checks, corrected visual steering, and measured scene ramp/descent traversal |
| Hybrid physics | `R/N/1–6`, auto/assisted/raw clutch/stall, engine braking, high-gear launch, money shift, handbrake/slope hold, timed burnout/prepared launch, accel/stability, signed reverse arc, combined grip, axle/surfaces/states and recovery | **Pass:** `HYBRID_PHYSICS_TESTS_OK` from a fresh temporary copy |
| Longitudinal load transfer | Neutral coast keeps load ≈ 1, braking shifts forward, throttle shifts rearward, trail-brake rotates more than sustained throttle, airborne relaxes to neutral | **Pass:** `WEIGHT_TRANSFER_TESTS_OK` |
| Input smoothing | Rise/fall caps single-tick change; NaN/Inf recover to finite; zero-rate freezes value; alternating raw never spikes; steer symmetric and bounded to [-1, 1] | **Pass:** `INPUT_SMOOTHING_TESTS_OK` |
| Air control | Airborne steer nudges yaw; first jump spends flip-charge with a bounded yaw impulse in the steered direction; second jump in the same air phase is a no-op; grounded contact refills charge | Verified inside `HYBRID_PHYSICS_TESTS_OK` |
| Transmission simplification | MANUAL_RAW is retired and any legacy state degrades to MANUAL_ASSIST; toggle is binary AUTO↔MANUAL; downshift into (redline, mechanical_limit] still produces the deterministic money-shift with axle shock and stress | Verified inside `HYBRID_PHYSICS_TESTS_OK` |
| HUD strip | DRIVE strip stays visible; DATA overlays on Tab; retired MANUAL_RAW label degrades to AUTO; guidance overlay appears only in ROTATION/CONTROLLED_SLIDE/OVERROTATION | **Pass:** `HUD_TESTS_OK` (unit checks for static helpers); scene visibility verified manually |
| Split HUD panels | Speed gauge (bottom-right), style card (top-right) and warnings panel (top-left) are always visible; DATA overlay only visible on Tab; `format_gear_line` hides RPM in AUTO and shows it in MANUAL | Verified inside `HUD_TESTS_OK` + `LOCAL_KART_TESTS_OK` |
| Sequence-based shifting | R↔N↔1..6 through repeated shift_up/shift_down; direction-change lockout blocks N→R above `reverse_lockout_speed`; retired `reverse_select` field is ignored | Verified inside `HYBRID_PHYSICS_TESTS_OK` |
| Reverse steering feel | `reverse_yaw_boost` amplifies the kinematic yaw target while backing up; existing reverse-arc geometry preserved | Verified inside `HYBRID_PHYSICS_TESTS_OK` |
| Flow/reward | Physical drift reachability, visible rank advance/hold, quality, countersteer/over-throttle penalty, combo, clean-exit boost and spending | **Pass:** `FLOW_TESTS_OK` using pure and measured input-sequence checks |
| Contextual guidance | Hidden in grip; entry/hold/danger phases; speed/angle/slip/saturation/yaw/surface/exposure response | **Pass:** `GUIDANCE_TESTS_OK` |
| Local feel lab | Bounded multipliers change runtime copies and preserve canonical data | **Pass:** `FEEL_TUNING_TESTS_OK` |
| Solo input replay | Replay v4 simultaneous pedals/clutch/handbrake/direction/shift/boost round-trip, v1/v2/v3 import, deep hostile validation, compatibility gates, demo expansion and measured simulation | **Pass:** `REPLAY_TESTS_OK`; F5/F6/F7 wiring also passes local smoke |
| Kart pair collisions | Equal/opposite normal/friction impulses, momentum/energy bounds, separation, off-center yaw and recovery severity | **Pass:** `COLLISION_TESTS_OK`; host/network pair scheduling remains next |
| Effective stats | Each stat changes actual simulation behavior | **Pass:** weight, acceleration, top speed, grip, handling, and drift have monotonic focused checks |
| Local kart smoke | Night lab, modular kart, narrow HUD, complete drivetrain readout/warnings, procedural RPM/slip/shift/money-shift/impact audio, marks/smoke/wheels, cameras, surfaces, Flow and boost | **Pass:** `LOCAL_KART_TESTS_OK` from a fresh temporary copy |
| Physics telemetry | Bounded JSONL preserves session/sample/end, state, guidance, and feel overrides | **Pass:** `TELEMETRY_TESTS_OK`; runtime records at 10 Hz with 4 MiB session cap |
| Network input security | sender identity, byte/rate bounds, spoof, per-peer sequence window and session reset | Not started; local payload shape/type/NaN/Inf/range/progression checks already pass |
| LAN lifecycle | join/leave/late join/hash/ready/start/build/reset | Not started |
| Snapshot recovery | loss/stale/reconciliation of full gameplay state | Not started |
| Eight-player profile | physics/RPC/particles/UI/log allocations | Not started |
| Two-machine soak | 15 minutes without stale/duplicate/divergent state | Not started; manual gate |
