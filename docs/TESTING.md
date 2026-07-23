# Testing

## Current automated check

```sh
godot --headless --rendering-method gl_compatibility --path . --script tests/test_boot.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_config.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_input_frame.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_environment.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_physics.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_flow.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_guidance.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_feel_tuning.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_replay.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_local_kart.gd
godot --headless --rendering-method gl_compatibility --path . --script tests/test_telemetry.gd
```

The checks cover cache-independent startup, canonical data/build hashes, the
exact project-owned input shape and progression, the pure hybrid model and every
public stat, contextual multivariate drift guidance, bounded non-mutating feel
overrides, and the playable adapter including keyboard/gamepad/replay routing,
real surface metadata, two HUD pages, marks, cameras, and night scene. Runtime
verification should be performed from a copy that
excludes `.godot` to preserve the clean-checkout property.

## Required progression

1. Strict configuration/version-upgrade/hash unit tests.
2. Pure build, drift/RWD, boost, jump, surface, reset, replay, and input tests.
3. Clean scene startup and laboratory smoke tests.
4. Two-process LAN lifecycle, manifest, authority, and reconciliation tests.
5. Hostile payload and RPC-rate tests.
6. Eight-player profiling with measured CPU, bandwidth, particles, HUD/log cost,
   and allocation behavior.
7. A 15-minute two-machine soak without duplicate/stale karts, stuck build state,
   unrecoverable divergence, or leaked session state.

The authoritative live matrix is [TEST_MATRIX.md](../TEST_MATRIX.md).
