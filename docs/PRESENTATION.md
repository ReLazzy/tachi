# Presentation and Assets

## Direction

The long-term visual direction is a playful mixed-media world with a pixel-art and
low-poly baseline. Different styles may replace visuals but must preserve scale,
collision, sockets, animation timing, silhouettes, and gameplay color language.

## Laboratory target

The diagnostic presentation uses a modular kart silhouette. Front wheels steer,
every wheel rolls from physical
speed, headlights illuminate the road, and tail/exhaust emission preserves
orientation. Rear smoke scales with physical slip/saturation; bounded world-space
tire strips use continuous speed/slip/saturation rather than a UI state string.
The compact HUD keeps the actionable DRIVE strip visible at all times (state,
compact speed / rank / boost, warnings, camera hint) and overlays the technical
DATA rows on Tab rather than swapping pages. RPM is only shown when the player
has switched to MANUAL (F4). The bottom-centred throttle-guidance card appears
only during ROTATION / CONTROLLED_SLIDE / OVERROTATION, and H hides/restores the
complete gameplay HUD. Chassis roll and pitch on `LeanPivot` derive from
`yaw_rate * speed`, `longitudinal_acceleration` and `chassis_squat`; they are
purely presentational and never influence physics. The terrain lab uses
emissive markings, variable time/weather lighting, practical lights, bounded fog,
moving cloud cover, visible rain/snow layers, a changing sky palette, and four
smoothed cameras cycled by C.
These effects read telemetry and never mutate the simulation.

The current audio is procedural placeholder work: an RPM/throttle engine layer,
slip/wheelspin tire layer, sequential-shift transient and collision transient.
They are spatial `AudioStreamGenerator` players and read the same authoritative
telemetry as HUD/effects; final recorded assets may replace them without changing
drivetrain or collision code.

Placeholder visuals must remain modular: body, wheels/rims, cabin, lights, spoiler,
exhaust/boost, rear smoke, camera rig, and procedural audio can be replaced by
licensed glTF/OGG assets without changing simulation. Palette and external strings
need safe fallbacks.

Smoke is presentation only and should reflect host-snapshot drift quality for remote
karts. Camera FOV/body lean, wheel motion, particles, and audio cannot write
authoritative state. Eight-player budgets must be measured before accepting them.

## Asset policy

- Track source/license/author and modification rights in an asset ledger.
- Prefer glTF 2.0, PNG/WebP, and OGG Vorbis.
- Keep collision/readability acceptance separate from visual approval.
- Do not commit `.godot`, generated imports, caches, telemetry, or logs.
- Photographic/real-person content requires rights and consent metadata; public
  content remains safe-for-work.
